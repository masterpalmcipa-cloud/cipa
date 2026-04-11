# WhatsApp Cloud API — configuração no backend (Firebase Functions)

Guia direto: secrets, leitura no código, versionamento e deploy.

---

## 1. Secrets e variáveis necessárias

| Nome | Obrigatório | O que é |
|------|-------------|---------|
| **`WHATSAPP_TOKEN`** | Sim (Secret) | Access token da Graph API para enviar mensagens (não coloque no Git nem no app). |
| **`WHATSAPP_PHONE_NUMBER_ID`** | Sim (Secret) | ID numérico do número WhatsApp Business na Cloud API (Meta). |
| **`WHATSAPP_API_VERSION`** | Não | Versão da API Graph, ex. `v21.0`. Se omitido, o código usa **`v21.0`**. Pode ser variável de ambiente “normal” (não precisa ser Secret). |

**Onde obter no Meta**

1. [Meta for Developers](https://developers.facebook.com/) → seu app → **WhatsApp** → **API Setup**.
2. **Phone number ID** → copie para `WHATSAPP_PHONE_NUMBER_ID`.
3. **Temporary access token** (testes) ou **System User + permanent token** (produção) → copie para `WHATSAPP_TOKEN`.

O número de destino da mensagem **não** é secret: vem do campo `whatsapp` da empresa no Firestore (E.164, só dígitos).

**Token expirado (erro “Session has expired” / validação de access token)**

Tokens temporários da Meta expiram (horas/dias). Em produção use **System User** com token de longa duração ou rotação conforme a documentação Meta. Quando o painel mostrar esse erro:

1. Gere um novo token no [Meta for Developers](https://developers.facebook.com/) (WhatsApp → API Setup ou System User).
2. Atualize o secret: `firebase functions:secrets:set WHATSAPP_TOKEN`
3. Faça **redeploy** das functions que enviam WhatsApp (ex.: `firebase deploy --only functions`).

---

## 2. Onde configurar no Firebase

### Opção A — Secrets (recomendado para token e phone number id)

No terminal (na máquina com `firebase login`):

```bash
firebase functions:secrets:set WHATSAPP_TOKEN
firebase functions:secrets:set WHATSAPP_PHONE_NUMBER_ID
```

O CLI pede o valor (cole o token / phone id). Repete para cada secret.

### Opção B — Versão da API (opcional, não sensível)

Pode definir no deploy ou no painel:

- **Google Cloud Console** → Cloud Functions → sua função → **Edit** → **Runtime environment variables** → adicione `WHATSAPP_API_VERSION` = `v21.0`

Ou use `.env` **só no emulador local** (não commitar):

```env
WHATSAPP_API_VERSION=v21.0
```

### Ligação secrets → funções

No código (`src/index.ts`), cada função que precisa do WhatsApp declara:

```ts
secrets: [WHATSAPP_TOKEN, WHATSAPP_PHONE_NUMBER_ID],
```

Sem isso, o deploy não injeta os valores em runtime.

---

## 3. Como o código lê os secrets

1. **Declaração** (uma vez por arquivo de funções):

```ts
import { defineSecret } from "firebase-functions/params";

const WHATSAPP_TOKEN = defineSecret("WHATSAPP_TOKEN");
const WHATSAPP_PHONE_NUMBER_ID = defineSecret("WHATSAPP_PHONE_NUMBER_ID");
```

2. **No handler**, depois que a função foi invocada:

```ts
const token = WHATSAPP_TOKEN.value();
const phoneId = WHATSAPP_PHONE_NUMBER_ID.value();
const apiVersion = process.env.WHATSAPP_API_VERSION?.trim() || "v21.0";

const env = createWhatsappEnv(token, phoneId, apiVersion);
```

3. **`createWhatsappEnv`** (`config/env.ts`) devolve um objeto **`WhatsappEnv`** usado só dentro do backend (`WhatsAppService`). O token **não** sai da função nem vai para Firestore/logs em texto claro.

---

## 4. Organização: phone number id, token e versão

| Conceito | Armazenamento | Uso no código |
|----------|----------------|---------------|
| **Access token** | Secret `WHATSAPP_TOKEN` | Header `Authorization: Bearer <token>` |
| **Phone Number ID** | Secret `WHATSAPP_PHONE_NUMBER_ID` | URL `https://graph.facebook.com/{version}/{phoneNumberId}/messages` |
| **Versão da API** | `WHATSAPP_API_VERSION` ou default `v21.0` | Mesmo segmento `{version}` na URL |

Fluxo único: tudo vira `WhatsappEnv` → apenas `WhatsAppService` monta a URL e o header.

---

## 5. Exemplo de `env.ts` (já no projeto)

Arquivo real: `src/config/env.ts`.

```ts
export interface WhatsappEnv {
  token: string;
  phoneNumberId: string;
  apiVersion: string;
}

export function createWhatsappEnv(
  token: string,
  phoneNumberId: string,
  apiVersion = "v21.0",
): WhatsappEnv {
  const t = token.trim();
  const p = phoneNumberId.trim();
  const v = apiVersion.trim() || "v21.0";
  if (!t || !p) {
    throw new Error("WHATSAPP_TOKEN e WHATSAPP_PHONE_NUMBER_ID são obrigatórios.");
  }
  return { token: t, phoneNumberId: p, apiVersion: v };
}

/** Só emulador / scripts locais com variáveis no ambiente */
export function loadWhatsappEnvFromProcess(): WhatsappEnv {
  return createWhatsappEnv(
    process.env.WHATSAPP_TOKEN ?? "",
    process.env.WHATSAPP_PHONE_NUMBER_ID ?? "",
    process.env.WHATSAPP_API_VERSION,
  );
}
```

---

## 6. Uso seguro (sem expor token)

**Fazer**

- Passar apenas `WhatsappEnv` para `WhatsAppService`.
- Usar `Authorization: Bearer ${this.env.token}` só no servidor.
- Em logs, mascarar IDs/URLs (ex.: substituir `phoneNumberId` por `<phoneId>` no debug).

**Não fazer**

- Logar `token`, resposta com token, ou `console.log(env)`.
- Colocar token em documentos Firestore, `logs_envio` ou mensagens de erro retornadas ao cliente.
- Commitar `.env` com secrets.

Trecho seguro já usado em `whatsapp_service.ts`: o `logger.debug` da URL **não** inclui o token; só sanitiza o phone id na URL.

---

## 7. Deploy passo a passo

1. Instalar dependências e compilar:

```bash
cd firebase/functions
npm install
npm run build
```

2. Garantir que os secrets existem no projeto Firebase:

```bash
firebase functions:secrets:set WHATSAPP_TOKEN
firebase functions:secrets:set WHATSAPP_PHONE_NUMBER_ID
```

3. (Opcional) Definir versão da API na função no GCP ou ignorar para usar `v21.0` padrão.

4. Na raiz do app (onde está `firebase.json`):

```bash
cd ../..
firebase deploy --only functions
```

(Com Functions v2, evite `functions:nome` no `--only` — use `functions` para publicar `onDenunciaCreatedWhatsapp` e `reenviarNotificacaoDenuncia`.)

5. Na primeira vez com secrets, confirme no console do Firebase que as funções listadas têm os secrets anexados.

**Plano Blaze** é necessário para funções que chamam APIs externas em produção.

---

## 8. Teste com uma denúncia “real”

**Pré-requisitos:** empresa em `empresas` com `ativo: true`, `whatsapp` em E.164 (ex. `5511999990000`), secrets configurados, função deployada.

### Via app (fluxo real)

1. Abra a URL pública: `/d/<slug-da-empresa>`.
2. Preencha e envie a denúncia.
3. No **Firestore**, abra o novo documento em `denuncias`:
   - `notificacaoWhatsappStatus` deve ir para `enviado` ou `erro`.
   - Se `enviado`, confira `notificacaoWhatsappEnviadoEm`.
4. Em `logs_envio`, veja o registro com `canal: "whatsapp"` e `status` / `resposta` (corpo da API, sem token).

### Via console (teste rápido)

1. Crie manualmente um documento em `denuncias` com os mesmos campos que o app grava (`empresaId`, `protocolo`, `mensagem`, `notificacaoWhatsappStatus: "pendente"`, etc.), **ou** duplique um documento de teste e mude o `protocolo`.

2. **Importante:** `onCreate` só dispara na **criação** de um documento novo, não em `update`.

3. Verifique o WhatsApp do número cadastrado na empresa e os campos/logs acima.

### Se falhar

- Veja **Logs** da Cloud Function no Firebase/Google Cloud.
- Erros comuns: token expirado, número de teste só para destinatários na lista do Meta, `whatsapp` da empresa sem DDI ou formato incorreto.

---

## Referência rápida da URL Graph

```
POST https://graph.facebook.com/{WHATSAPP_API_VERSION}/{WHATSAPP_PHONE_NUMBER_ID}/messages
Authorization: Bearer {WHATSAPP_TOKEN}
Content-Type: application/json
```

Corresponde a `WhatsappEnv` + `WhatsAppService` neste repositório.

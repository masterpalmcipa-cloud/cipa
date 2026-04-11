# Cloud Functions — MasterPalm CIPA (WhatsApp)

Funções exportadas:

| Export | Tipo | Descrição |
|--------|------|-----------|
| `onDenunciaCreatedWhatsapp` | Firestore `onDocumentCreated` em `denuncias/{id}` | Envia alerta na criação da denúncia |
| `onPsicoSessaoCreatedWhatsapp` | Firestore `onDocumentCreated` em `psico_sessoes/{id}` | Avisa números de apoio psicológico (nova sessão) |
| `onPsicoSessaoCreatedBoasVindas` | Firestore `onDocumentCreated` em `psico_sessoes/{id}` | Primeira mensagem automática (prazo / acolhimento) |
| `psicoIaResponder` | Callable HTTPS (público) | Resposta do assistente Gemini no chat de apoio |
| `retornoPsicoSessao` | Callable HTTPS (público) | Retorno anônimo por protocolo + PIN |
| `reenviarNotificacaoDenuncia` | Callable HTTPS | Reenvio manual pelo painel admin |
| `registrarUsuarioAdminCipa` | Callable HTTPS | Conclui cadastro no painel após `createUser` (free = trial 7 dias; pagos = `pendente` até pagamento) |

Região: `southamerica-east1` (definida em `src/index.ts`).

## Secrets obrigatórios (produção)

| Secret | Obrigatório | Descrição |
|--------|-------------|-----------|
| `WHATSAPP_TOKEN` | Sim | Token de acesso da Meta (Cloud API) |
| `WHATSAPP_PHONE_NUMBER_ID` | Sim | Phone Number ID do app WhatsApp |
| `GEMINI_API_KEY` | Sim para IA no chat | Chave da API Google AI (Gemini) — [Google AI Studio](https://aistudio.google.com/apikey) |
| `WHATSAPP_API_VERSION` | Não | Variável de ambiente na função (padrão `v21.0`) |

O cadastro (**Criar conta**) gera automaticamente um documento em `empresas/` e vincula o admin — **não** é necessário secret de empresa nem convite.

O cadastro usa **plano de contrato** escolhido no app. Plano **free**: `em_trial` com 7 dias. Planos **pagos**: `pendente` até confirmação no Mercado Pago (sem trial adicional).

**Nunca** coloque o token WhatsApp no app Flutter nem no repositório.

### Configurar secrets (Firebase CLI)

Na raiz do app (`cipa_denuncias`), com o projeto correto (`firebase use masterpalm-cipa` ou alias):

```bash
firebase functions:secrets:set WHATSAPP_TOKEN
firebase functions:secrets:set WHATSAPP_PHONE_NUMBER_ID
firebase functions:secrets:set GEMINI_API_KEY
```

A função `psicoIaResponder` declara `secrets: [GEMINI_API_KEY]` — sem esse secret, a aba “Apoio com IA” no app retorna erro ao gerar resposta.

Modelo local de variáveis: copie `firebase/functions/.env.example` para `.env` (ignorado pelo Git) apenas para testes com emulador.

(opcional, como env da função no console ou via `firebase functions:config` legado — preferível manter só secrets acima e usar `WHATSAPP_API_VERSION` no Console → Functions → variáveis de ambiente, se necessário)

As funções já declaram `secrets: [WHATSAPP_TOKEN, WHATSAPP_PHONE_NUMBER_ID]` no código.

### Deploy

Com **Cloud Functions v2**, um único `--only` com **vários nomes separados por vírgula** costuma falhar no CLI (*No function matches given --only filters*), sobretudo no **PowerShell**.

**Opção A — subir só os dois triggers WhatsApp (recomendado):** na raiz do app (`cipa_denuncias`, onde está `firebase.json`):

```bash
npm run build --prefix firebase/functions
firebase deploy --only functions:onDenunciaCreatedWhatsapp --only functions:onPsicoSessaoCreatedWhatsapp
```

Ou use o atalho na raiz: `npm run deploy:functions:whatsapp-triggers`.

**Opção B — PowerShell com aspas** (um único argumento):

```powershell
npm run build --prefix firebase/functions
firebase deploy --only "functions:onDenunciaCreatedWhatsapp,functions:onPsicoSessaoCreatedWhatsapp"
```

**Opção C — duas execuções:**

```bash
firebase deploy --only functions:onDenunciaCreatedWhatsapp
firebase deploy --only functions:onPsicoSessaoCreatedWhatsapp
```

**Opção D — pacote inteiro** (sempre funciona):

```bash
cd firebase/functions
npm ci
npm run build
cd ../..
firebase deploy --only functions
```

Ou use o script na raiz do app: `scripts/deploy_cipa.ps1` / `deploy_cipa.sh`, se existirem.

### Testar

1. Crie uma denúncia pelo fluxo público (Firestore `denuncias`).
2. Veja logs: Firebase Console → Functions → Logs, ou `firebase functions:log`.
3. Confira `notificacaoWhatsappStatus` e coleção `logs_envio` no Firestore.
4. No admin, use **Reenviar** e valide a callable com usuário em `usuarios_admin`.

### Emuladores (opcional)

```bash
cd firebase/functions
npm run build
firebase emulators:start --only functions
```

Secrets reais não são injetados no emulador da mesma forma; use variáveis de ambiente locais apenas para desenvolvimento.

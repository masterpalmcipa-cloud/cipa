# Configuração Firebase, Web, Android — Canal CIPA

## Pré-requisitos

- Conta [Firebase](https://console.firebase.google.com/)
- Flutter SDK instalado (`flutter doctor`)
- Node.js 20+ (para Cloud Functions)
- Firebase CLI: `npm install -g firebase-tools` e `firebase login`

---

## 7. Passo a passo — Firebase (projeto `masterpalm-cipa`)

1. **Criar projeto** no Firebase Console.
2. **Registrar apps**
   - Android: informe o package `com.masterpalm.cipa.cipa_denuncias` (ou o que você definir em `android/app/build.gradle.kts`).
   - Web: registre o app Web e copie as credenciais.
3. **Ativar serviços**
   - **Authentication** → método **E-mail/senha**.
   - **Firestore** → modo de teste inicialmente; depois publique as regras em `firebase/firestore.rules`.
   - **Storage** → publique `firebase/storage.rules`. No plano **Spark**, o Console costuma **bloquear** o Storage até **upgrade para Blaze**; depois do upgrade, use **Get Started** no Storage e só então `firebase deploy --only storage`.
   - **Functions** — o **deploy** de Cloud Functions **v2** (este projeto) exige projeto no plano **Blaze**. No plano Spark (gratuito), Firestore e Hosting funcionam, mas `firebase deploy --only functions` **falha** até você fazer upgrade em [Uso e faturamento](https://console.firebase.google.com/project/_/usage/details). O uso costuma permanecer dentro da cota gratuita se o tráfego for baixo; revise os preços no site do Firebase/Google Cloud.
4. **Gerar `lib/firebase_options.dart` no Flutter**

   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```

   Selecione o projeto e as plataformas Android e Web. Isso **substitui** o arquivo placeholder `lib/firebase_options.dart`.

5. **Projeto Firebase na CLI**

   - Copie `.firebaserc.example` para `.firebaserc` (ajuste o ID do projeto se for outro) ou rode `firebase use masterpalm-cipa` / `firebase use cipa` (alias) ou `firebase use --add`.
   - Todos os comandos `firebase deploy` abaixo devem ser executados na pasta `cipa_denuncias`.

6. **Regras e índices**

   ```bash
   firebase deploy --only firestore:rules,firestore:indexes
   firebase deploy --only storage
   ```

   **CORS no bucket (Flutter Web):** o widget de imagens do app usa `WebHtmlElementStrategy.prefer` para URLs do Storage (evita o erro *No Access-Control-Allow-Origin* com `Image.network` em modo fetch). Se precisar de pedidos `fetch`/XHR diretos ao bucket, aplique CORS no GCS com [Google Cloud SDK](https://cloud.google.com/sdk/docs/install): `gsutil cors set firebase/storage-cors.json gs://NOME_DO_BUCKET` (o nome aparece em Firebase Console → Storage; ex.: `masterpalm-cipa.appspot.com` ou `masterpalm-cipa.firebasestorage.app`). Em produção, restrinja `origin` em `firebase/storage-cors.json` ao domínio do Hosting em vez de `*`.

   Índices em `firebase/firestore.indexes.json` cobrem as consultas reais do app (`denuncias` por `empresaId` + `createdAt`, `denuncia_historico` e `logs_envio` por `denunciaId` + `createdAt`). Filtros de status/categoria/tipo na lista admin são **no cliente**, sem índice extra.

7. **Deploy automatizado (recomendado)**

   - Sempre a partir da pasta **`cipa_denuncias`**, ou use o atalho na raiz do repositório `MasterPalm Cipa`.
   - **PowerShell (Windows), dentro de `cipa_denuncias`:** `.\scripts\deploy_cipa.ps1`
   - **PowerShell a partir da pasta `MasterPalm Cipa`:** `.\scripts\deploy_cipa.ps1` (atalho que chama `cipa_denuncias\scripts\deploy_cipa.ps1`)
   - **Bash:** `chmod +x scripts/deploy_cipa.sh && ./scripts/deploy_cipa.sh` (em `cipa_denuncias`, ou o atalho em `MasterPalm Cipa/scripts/`)
   - Variável opcional: `FIREBASE_PROJECT` (padrão `masterpalm-cipa`).
   - O script sobe Firestore (rules + indexes), tenta Storage, depois **todas** as Cloud Functions exportadas em `firebase/functions` (`firebase deploy --only functions` — necessário porque o filtro `functions:nome` costuma falhar com Functions v2 no CLI). **Não** inclui Hosting (rode `flutter build web --release` e depois `firebase deploy --only hosting`).
   - **Primeira vez no Storage:** no [Console Storage](https://console.firebase.google.com/) do projeto, use **Começar / Get Started**. Se o passo 2 do script avisar, ative o Storage e rode `firebase deploy --only storage`.
   - **Cloud Functions:** o passo 3 **só funciona** com projeto no plano **Blaze**. Sem upgrade, use `CIPA_SKIP_FUNCTIONS=1` no ambiente para pular Functions e ainda assim publicar Firestore/Storage (quando Storage estiver ativo).

8. **Seed inicial (empresa + admin + opcional denúncia de teste)**

   Requer credenciais Admin: defina `GOOGLE_APPLICATION_CREDENTIALS` para um JSON de conta de serviço com permissões Firestore + Auth, ou use `gcloud auth application-default login`.

   **CMD:**
   ```bash
   cd firebase/scripts
   npm install
   set FIREBASE_PROJECT_ID=masterpalm-cipa
   set GOOGLE_APPLICATION_CREDENTIALS=C:\caminho\service-account.json
   npm run seed
   ```

   **PowerShell (Windows):** use `$env:...` em vez de `set`:
   ```powershell
   cd firebase/scripts
   npm install
   $env:FIREBASE_PROJECT_ID = "masterpalm-cipa"
   $env:GOOGLE_APPLICATION_CREDENTIALS = "C:\caminho\completo\service-account.json"
   npm run seed
   ```

   Opcional (dispara trigger WhatsApp se as Functions estiverem ativas e com secrets):

   ```bash
   npm run seed -- --with-denuncia
   ```

   Variáveis úteis: `CIPA_EMPRESA_SLUG`, `CIPA_EMPRESA_NOME`, `CIPA_EMPRESA_WHATSAPP`, `CIPA_ADMIN_EMAIL`, `CIPA_ADMIN_PASSWORD`, `CIPA_ADMIN_NOME`, `CIPA_ADMIN_UID` (se o usuário Auth já existir — só grava `usuarios_admin`).

9. **Usuário administrador (manual, se não usar o seed)**

   - Crie um usuário em **Authentication** (e-mail/senha).
   - No Firestore, crie o documento `usuarios_admin/{UID_DO_AUTH}` com campos, por exemplo:

     - `nome`, `email`
     - `empresaIds`: array de IDs de documentos em `empresas` que esse usuário pode gerir
     - `role`: `"admin"` ou `"leitor"`
     - `ativo`: `true`

10. **Empresa de teste**

   - Use o seed acima, o painel **Empresas → Nova empresa** (após login), ou crie manualmente em `empresas` com `slug`, `whatsapp`, `ativo: true`, etc.
   - O QR Code deve apontar para: `https://SEU_DOMINIO/d/SEU-SLUG`.

11. **WhatsApp Cloud API (backend)**

    - Guia de secrets, deploy e teste: **`firebase/functions/README.md`**.
    - Configure o app no [Meta for Developers](https://developers.facebook.com/) e obtenha **Phone number ID** e **token** de acesso.
    - Nas Cloud Functions, use **Secrets**: `WHATSAPP_TOKEN`, `WHATSAPP_PHONE_NUMBER_ID`; opcionalmente env `WHATSAPP_API_VERSION` (ex.: `v21.0`).
    - Deploy (ou use `scripts/deploy_cipa.ps1` / `deploy_cipa.sh`):

     ```bash
     cd firebase/functions
     npm install
     cd ../..
     firebase deploy --only functions
     ```

    O trigger `onDenunciaCreatedWhatsapp` roda no **create** de `denuncias`. A callable `reenviarNotificacaoDenuncia` serve ao reenvio manual no admin. Tokens **nunca** ficam no app Flutter.

---

## Hosting (Firebase) — produção

1. Na pasta do app **`cipa_denuncias`** (onde está o `firebase.json`), o **hosting** aponta para `build/web` com **rewrites** `**` → `/index.html` (SPA com GoRouter).
2. Associe o projeto: copie `.firebaserc.example` para `.firebaserc` e ajuste o ID, ou `firebase use --add`.
3. Após `flutter build web --release`:

   ```bash
   firebase deploy --only hosting
   ```

4. Domínio personalizado: Firebase Console → Hosting → **Add custom domain** e siga o assistente de DNS.

Checklist e passos de homologação: veja **`PRODUCAO_HOMOLOGACAO.md`**.

---

## 8. Testar no Flutter Web

1. Conclua o `flutterfire configure` e confirme que o app Web está registrado no Firebase.
2. No diretório do projeto:

   ```bash
   cd cipa_denuncias
   flutter run -d chrome
   ```

3. Rotas úteis:
   - `/` — splash / atalho admin
   - `/d/meu-slug` — formulário público (substitua `meu-slug` pelo slug da empresa)
   - `/admin/login` — painel

4. Para **build** de produção (hospedar em Firebase Hosting ou outro):

   ```bash
   flutter build web --release
   ```

   O output fica em `build/web`. Configure o domínio e HTTPS no Hosting.

---

## 9. Testar no Android

1. Conecte um dispositivo USB com depuração USB ativa **ou** inicie um emulador (com Google Play se for usar serviços Google).
2. Confirme que `google-services.json` foi gerado pelo `flutterfire configure` em `android/app/`.
3. Execute:

   ```bash
   cd cipa_denuncias
   flutter run
   ```

   Ou escolha o dispositivo: `flutter devices` e `flutter run -d <id>`.

4. Permissões: o app pode solicitar acesso à galeria para anexo de imagem na denúncia.

---

## Observações de segurança

- Revise `firebase/firestore.rules` e `firebase/storage.rules` antes de produção.
- Limite tamanho/tipo de upload (já previsto nas regras de Storage e no app).
- O envio WhatsApp é **somente** na Function; o Firestore continua sendo a fonte da verdade.
- **Storage (`denuncias/…`):** o upload público ocorre sem login; a escrita é limitada por tamanho/MIME, mas qualquer cliente pode gravar nesse path (necessário para o fluxo atual). Mitigações adicionais (ex.: App Check) são opcionais.
- **`usuarios_admin`:** o próprio admin autenticado pode fazer `arrayUnion` em `empresaIds` ao criar empresa no app; não pode alterar `role`, `email`, `nome` nem remover vínculos existentes via regra.

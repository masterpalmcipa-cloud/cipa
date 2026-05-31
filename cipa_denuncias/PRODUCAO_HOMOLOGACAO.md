# Produção, homologação e checklist — MasterPalm CIPA

## Publicar Web (Firebase Hosting)

1. Na pasta do app (`cipa_denuncias`), associe o projeto Firebase (copie `.firebaserc.example` → `.firebaserc` ou rode `firebase use --add`).
2. Gere opções reais: `flutterfire configure` (substitui `lib/firebase_options.dart`).
3. Build de produção (App Check Web):

   ```bash
   flutter build web --release --dart-define=APP_CHECK_RECAPTCHA_SITE_KEY=SEU_SITE_KEY
   ```

4. Deploy:

   ```bash
   firebase deploy --only hosting
   ```

5. **SPA / GoRouter:** `firebase.json` com rewrites `**` → `/index.html`.
6. **Domínio:** Firebase Console → Hosting → custom domain.

## Android (Play Store)

1. Copie `android/key.properties.example` → `android/key.properties` (não commitar).
2. Gere keystore (exemplo no `.example`).
3. Build:

   ```bash
   flutter build appbundle --release
   ```

Sem `key.properties`, o release local ainda usa debug signing (apenas para teste).

## Secrets obrigatórios (Firebase Functions)

| Secret / env | Uso |
|--------------|-----|
| `WHATSAPP_TOKEN` | Alertas WhatsApp (fallback plataforma) |
| `WHATSAPP_PHONE_NUMBER_ID` | Graph API |
| `EMAIL_SMTP_URL` | E-mails de alerta |
| `EMAIL_FROM` | Remetente |
| `PUBLIC_APP_BASE_URL` | Links nos e-mails |
| `MERCADOPAGO_SAAS_ACCESS_TOKEN` | Checkout assinatura SaaS |
| `MERCADOPAGO_SAAS_WEBHOOK_SECRET` | **Obrigatório em produção** — assinatura webhook MP |
| `GEMINI_API_KEY` | Apoio psicológico com IA (opcional) |
| `ENFORCE_APP_CHECK_CRITICAL` | `true` ou `1` em produção |
| `WHATSAPP_API_VERSION` | Opcional (default `v21.0`) |

Configure:

```bash
firebase functions:secrets:set WHATSAPP_TOKEN
firebase functions:secrets:set WHATSAPP_PHONE_NUMBER_ID
# ... demais secrets
```

Variável de ambiente (não secret): `ENFORCE_APP_CHECK_CRITICAL=true` nas funções críticas.

## App Check

1. Firebase Console → App Check → registrar apps (Web reCAPTCHA v3, Android Play Integrity).
2. Enforcement em **Cloud Functions** e **Firestore** (após homologar fluxos).
3. Web build com `APP_CHECK_RECAPTCHA_SITE_KEY`.

## Deploy backend

```bash
cd firebase/functions && npm install && npm run build
cd ../..
firebase deploy --only functions,firestore:rules
```

Funções novas/relevantes: `criarPsicoSessaoPublica`, `psicoChatVisitante`, `verificarLimiteDenunciaPublica`, `reconciliarPagamentoSaas`, `expirarAssinaturasSaasDiario`.

## QR Code

`https://SEU_DOMINIO/d/SLUG_DA_EMPRESA` — `slug` em `empresas`, `ativo: true`.

## Testes manuais pós-deploy

### Denúncia pública

- [ ] `/d/{slug}` envia denúncia; rate limit após muitos envios.
- [ ] `notificacaoWhatsappStatus` → `enviado` ou `erro`.
- [ ] `logs_envio` canal whatsapp.

### Apoio psicológico

- [ ] Criar sessão → protocolo + PIN; botão “Ir para conversa” com token (sem ler Firestore direto).
- [ ] Retorno protocolo+PIN; após 8 erros, bloqueio temporário.
- [ ] Chat humano e IA (se habilitada) via callables.
- [ ] Admin vê sessão/mensagens no painel.

### SaaS / Mercado Pago

- [ ] Onboarding plano free → trial 7 dias.
- [ ] Checkout mensal → webhook `approved` → `saasBilling` ativa + `usuarios_admin` espelhado.
- [ ] Pagamento `pending` → `cobrancas_saas` = `pendente_mp`.
- [ ] Pagamento rejeitado → `rejeitada`.
- [ ] Aba Cobranças → **Reconciliar** em cobrança pendente (se webhook falhou).
- [ ] Após `assinaturaExpiraEm` no passado, job diário marca `vencida` e bloqueia painel.

### Segurança

- [ ] Webhook MP sem assinatura válida → HTTP 403.
- [ ] Callables críticas sem App Check (com enforce ligado) → falha controlada.
- [ ] Cliente não lê `psico_sessoes` nem `pinHash` no Firestore.

## LGPD

Textos em `/privacidade` e `/termos` são modelo — revisão jurídica pendente antes de escala comercial.

## Checklist legado (admin)

- [ ] Login, denúncias, reenviar WhatsApp, logout.
- [ ] Empresa inativa bloqueia canal público.

# Deploy MasterPalm CIPA

## Pré-requisitos

- Flutter SDK (stable) e `flutter doctor` sem bloqueios para as plataformas alvo.
- Node.js 20+ para Cloud Functions.
- Firebase CLI (`npm i -g firebase-tools`), login `firebase login`.
- Projeto Firebase com **Authentication** (e-mail/senha), **Firestore**, **Storage**, **Functions**, **App Check** e **Crashlytics** (Android/iOS) habilitados conforme o app.

## Variáveis e segredos (Functions)

No diretório `firebase/functions`, configure segredos e parâmetros usados em `src/index.ts` (Mercado Pago SaaS, WhatsApp, Gemini, etc.) via `firebase functions:secrets:set` ou console Firebase, conforme já documentado no código.

## Ordem sugerida de deploy

1. **Regras e índices**
   - `firebase deploy --only firestore:rules`
   - `firebase deploy --only storage`
2. **Cloud Functions**
   - `cd firebase/functions && npm ci && npm run build`
   - `firebase deploy --only functions`
3. **App**
   - Web: `flutter build web` e hospedar em Hosting (ex.: `firebase deploy --only hosting`) ou outro CDN.
   - Android: configurar assinatura, `flutter build apk` ou `appbundle`, e publicar na Play Console.

## App Check

O app chama funções sensíveis com App Check. Garanta provedores (reCAPTCHA v3 na web; Play Integrity / DeviceCheck no mobile) e que os ambientes de build usam as mesmas chaves configuradas no Firebase Console.

## Crashlytics (mobile)

Com `firebase_crashlytics` no `pubspec.yaml`, no Android aplique o plugin Crashlytics no Gradle conforme a [documentação FlutterFire](https://firebase.google.com/docs/crashlytics/get-started?platform=flutter). Faça um build de release e abra o app para validar o painel do Crashlytics.

## Webhook Mercado Pago (assinatura SaaS)

A URL do webhook está ligada ao projeto e região (`mercadopagoWebhookSaas`). Configure o mesmo endpoint no painel do Mercado Pago para o access token da conta que recebe os planos.

## Pós-deploy

- Smoke test: login admin, verificação de e-mail, onboarding de plano, denúncia pública de teste.
- Conferir logs das Functions e regras do Firestore em caso de `permission-denied`.

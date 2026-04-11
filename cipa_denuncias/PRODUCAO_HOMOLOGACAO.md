# Produção, homologação e checklist — MasterPalm CIPA

## Publicar Web (Firebase Hosting)

1. Na pasta do app (`cipa_denuncias`), associe o projeto Firebase (copie `.firebaserc.example` → `.firebaserc` ou rode `firebase use --add`).
2. Gere opções reais: `flutterfire configure` (substitui `lib/firebase_options.dart`).
3. Build de produção:

   ```bash
   flutter build web --release
   ```

4. Deploy do site:

   ```bash
   firebase deploy --only hosting
   ```

5. **SPA / GoRouter:** o `firebase.json` já define `rewrites` de `**` → `/index.html`, para `/d/:slug`, `/admin/*` e refresh no navegador funcionarem.
6. **Domínio:** Firebase Console → Hosting → **Add custom domain** → siga verificação DNS (A/AAAA ou CNAME conforme indicado).

## Secrets e backend (resumo)

| Onde | O quê |
|------|--------|
| Firebase → Functions → Secrets | `WHATSAPP_TOKEN`, `WHATSAPP_PHONE_NUMBER_ID` |
| Opcional env na função | `WHATSAPP_API_VERSION` (ex.: `v21.0`) |
| Nunca no app Flutter | token WhatsApp |

Deploy das functions (após `npm run build` em `firebase/functions`):

```bash
firebase deploy --only functions
```

Nomes exportados no código TypeScript: `onDenunciaCreatedWhatsapp`, `reenviarNotificacaoDenuncia`.

## QR Code real

Gere um QR apontando para:

`https://SEU_DOMINIO/d/SLUG_DA_EMPRESA`

O `SLUG_DA_EMPRESA` deve ser exatamente o campo `slug` do documento em `empresas` (empresa ativa).

## Empresa inicial (Firestore ou app admin)

- Coleção `empresas`: `nome`, `slug`, `whatsapp` (E.164), `ativo: true`, `permitirAnonima` / `permitirIdentificada`, etc.

## Admin inicial

1. **Automático:** `firebase/scripts` → `npm install` e `npm run seed` (veja `CONFIGURACAO.md` — credenciais `GOOGLE_APPLICATION_CREDENTIALS`).
2. **Manual:** Authentication (e-mail/senha) + Firestore `usuarios_admin/{UID}` com `email`, `nome`, `empresaIds`, `role`, `ativo: true`.

## Teste ponta a ponta (rápido)

1. Abrir `/d/slug` → enviar denúncia → protocolo na tela de sucesso.
2. Firestore: documento em `denuncias`; opcional imagem em Storage.
3. Function: `notificacaoWhatsappStatus` e `logs_envio`.
4. Admin: login → lista → detalhe → status → reenviar WhatsApp → logout.

---

## Checklist de homologação (produção)

Marque após validar em ambiente real (staging/prod).

### Público

- [ ] `/` carrega (splash / início).
- [ ] `/d/{slug}` com slug válido e empresa ativa: formulário e envio OK.
- [ ] `/d/{slug}` com slug inexistente ou empresa inativa: mensagem amigável, sem crash.
- [ ] `/d/` ou slug vazio: mensagem de link inválido.
- [ ] `/d/{slug}/sucesso?p=...`: protocolo exibido e copiável.
- [ ] Refresh (F5) em `/d/...` e `/admin/...` não quebra (Hosting com rewrite).
- [ ] Upload de imagem opcional (tamanho/tipo dentro do permitido).

### Firestore / WhatsApp

- [ ] Denúncia criada com `status=recebida`, `notificacaoWhatsappStatus=pendente` → após function, `enviado` ou `erro` coerente.
- [ ] `logs_envio` com registro do canal WhatsApp quando a function roda.

### Admin

- [ ] `/admin/login`: login OK; usuário sem `usuarios_admin` vê bloqueio e pode sair.
- [ ] Rotas `/admin/dashboard`, `/admin/denuncias`, `/admin/denuncias/:id` exigem sessão + admin ativo.
- [ ] Lista: busca/filtros; clique abre detalhe.
- [ ] Detalhe: dados completos; alteração de status persiste e `updatedAt` muda.
- [ ] Reenviar alerta WhatsApp: loading + feedback; sem token no cliente.
- [ ] Logout e novo login estáveis.

### QR / edge cases

- [ ] QR com URL de produção abre o canal correto.
- [ ] Empresa inativa: canal indisponível (público).
- [ ] Empresa sem anônima e sem identificada: mensagem de indisponível.

### Segurança básica (revisão)

- [ ] Regras Firestore e Storage publicadas e alinhadas ao fluxo atual.
- [ ] Nenhum segredo WhatsApp no repositório nem no app.

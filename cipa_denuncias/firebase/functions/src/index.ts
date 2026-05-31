import "./admin_init";
import * as admin from "firebase-admin";
import { setGlobalOptions } from "firebase-functions/v2";
import { onDocumentCreated, onDocumentDeleted, onDocumentUpdated } from "firebase-functions/v2/firestore";
import { onCall, onRequest, HttpsError } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { defineSecret, defineString } from "firebase-functions/params";

import { createDenunciaNotificationService } from "./services/denuncia_notification_service";
import {
  executarConfirmarUploadAnexoDenuncia,
  type ConfirmarUploadAnexoPayload,
} from "./services/confirmar_upload_anexo_denuncia";
import {
  executarPrepararUploadAnexoDenuncia,
  type PrepararUploadAnexoPayload,
} from "./services/preparar_upload_anexo_denuncia";
import {
  executarConsultarAcompanhamentoDenuncia,
  type ConsultarAcompanhamentoPayload,
} from "./services/consultar_acompanhamento_denuncia";
import {
  executarRetornoPsicoSessao,
  type RetornoPsicoSessaoPayload,
} from "./services/retorno_psico_sessao";
import { seedBoasVindasPsico } from "./services/seed_boas_vindas_psico";
import {
  executarPsicoIaResponder,
  type PsicoIaResponderPayload,
} from "./services/psico_ia_responder";
import {
  executarRegistrarUsuarioAdminCipa,
  type RegistrarUsuarioAdminPayload,
} from "./services/registrar_usuario_admin_cipa";
import {
  executarConcluirOnboardingPlanoSaas,
  type ConcluirOnboardingPlanoPayload,
} from "./services/concluir_onboarding_plano_saas";
import { executarCancelarRenovacaoSaas } from "./services/cancelar_renovacao_saas";
import {
  executarCriarUsuarioAdminPeloDono,
  type CriarUsuarioAdminPeloDonoPayload,
} from "./services/criar_usuario_admin_pelo_dono";
import { logger } from "./utils/logger";
import {
  executarCriarCheckoutSaas,
  executarEspelharSaasBillingLegado,
  type CriarCheckoutSaasPayload,
} from "./saas/saas_checkout_callable";
import { assertCriticalAppCheck } from "./security/critical_app_check";
import { assertRateLimit } from "./security/rate_limit";
import { callableClientIp } from "./security/callable_request_utils";
import {
  executarCriarPsicoSessaoPublica,
  type CriarPsicoSessaoPublicaPayload,
} from "./services/criar_psico_sessao_publica";
import {
  executarPsicoChatVisitante,
  type PsicoChatVisitantePayload,
} from "./services/psico_chat_visitante";
import {
  executarVerificarLimiteDenunciaPublica,
  type VerificarLimiteDenunciaPayload,
} from "./services/verificar_limite_denuncia_publica";
import { executarReconciliarPagamentoSaas, type ReconciliarPagamentoSaasPayload } from "./saas/reconciliar_pagamento_saas";
import { executarExpirarAssinaturasSaas } from "./saas/expirar_assinaturas_saas";
import { criarHandlerWebhookSaas } from "./saas/saas_webhook_http";
import { createPsicoNotificationService } from "./services/psico_notification_service";
import {
  processDenunciaEmailNotification,
  processPsicoNovaMensagemVisitanteEmail,
  processPsicoNovaSessaoEmail,
} from "./services/email_notificacoes_service";
import {
  processIntegrationsOnDenunciaAtualizada,
  processIntegrationsOnDenunciaCriada,
} from "./services/post_denuncia_integrations";
import {
  notifyPsicoVisitanteMensagemPushIfEligible,
  notifyTenantAdminsPush,
} from "./services/fcm_tenant_notify";
import { resolveWhatsappEnvForEmpresa } from "./services/whatsapp_env_resolver";
import { executarSalvarWhatsappCloudApi, type SalvarWhatsappCloudApiPayload } from "./services/salvar_whatsapp_cloud_api";
import {
  applyDenunciaCreate,
  applyDenunciaDelete,
  applyDenunciaUpdate,
} from "./services/compliance_metricas_diarias";
import {
  executarRebuildComplianceMetricasDiarias,
  type RebuildComplianceMetricasPayload,
} from "./services/rebuild_compliance_metricas_callable";

const db = admin.firestore();

setGlobalOptions({ region: "southamerica-east1", maxInstances: 10 });

const WHATSAPP_TOKEN = defineSecret("WHATSAPP_TOKEN");
const WHATSAPP_PHONE_NUMBER_ID = defineSecret("WHATSAPP_PHONE_NUMBER_ID");
const GEMINI_API_KEY = defineSecret("GEMINI_API_KEY");
/** Access token da conta Mercado Pago que recebe assinaturas SaaS MasterPalm (não confundir com credenciais do tenant). */
const MERCADOPAGO_SAAS_ACCESS_TOKEN = defineSecret("MERCADOPAGO_SAAS_ACCESS_TOKEN");
/** Segredo de assinatura do webhook (painel MP). Vazio = não valida `x-signature` (legado). */
const MERCADOPAGO_SAAS_WEBHOOK_SECRET = defineString("MERCADOPAGO_SAAS_WEBHOOK_SECRET", { default: "" });
/** URL de conexão SMTP (nodemailer), ex.: `smtps://USER:PASS@smtp.sendgrid.net:465` */
const EMAIL_SMTP_URL = defineSecret("EMAIL_SMTP_URL");
/** Remetente, ex.: `MasterPalm CIPA <noreply@suaempresa.com>` */
const EMAIL_FROM = defineSecret("EMAIL_FROM");
/** URL do app publicado, ex.: `https://cipa.suaempresa.com` (links nos e-mails) */
const PUBLIC_APP_BASE_URL = defineSecret("PUBLIC_APP_BASE_URL");

/**
 * Trigger: criação em `denuncias/{denunciaId}` (estrutura centralizada do app).
 * Para subcoleção `empresas/{id}/denuncias/{id}`, crie um segundo trigger apontando para esse path.
 */
export const onDenunciaCreatedWhatsapp = onDocumentCreated(
  {
    document: "denuncias/{denunciaId}",
    secrets: [
      WHATSAPP_TOKEN,
      WHATSAPP_PHONE_NUMBER_ID,
      EMAIL_SMTP_URL,
      EMAIL_FROM,
      PUBLIC_APP_BASE_URL,
    ],
  },
  async (event) => {
    const denunciaId = event.params.denunciaId as string;

    try {
      const denSnap = await db.collection("denuncias").doc(denunciaId).get();
      const empresaId = String(denSnap.data()?.empresaId ?? "").trim();
      const apiVersion = process.env.WHATSAPP_API_VERSION?.trim() || "v21.0";
      const waEnv = await resolveWhatsappEnvForEmpresa(db, empresaId, {
        token: WHATSAPP_TOKEN.value(),
        phoneId: WHATSAPP_PHONE_NUMBER_ID.value(),
        apiVersion,
      });
      if (!waEnv) {
        await db
          .collection("denuncias")
          .doc(denunciaId)
          .update({
            notificacaoWhatsappStatus: "erro",
            notificacaoWhatsappErro:
              "WhatsApp Cloud API não configurada: em Configuração cadastre o token e o Phone number ID (Meta) da empresa, ou os segredos WHATSAPP_* da plataforma.".slice(
                0,
                1000,
              ),
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
        return;
      }

      const service = createDenunciaNotificationService(db, waEnv);

      await service.processDenunciaNotification(denunciaId, { force: false });
    } catch (e: unknown) {
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("onDenunciaCreatedWhatsapp falhou", { denunciaId, msg });
      try {
        await db
          .collection("denuncias")
          .doc(denunciaId)
          .update({
            notificacaoWhatsappStatus: "erro",
            notificacaoWhatsappErro: `Config/execução: ${msg}`.slice(0, 1000),
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
      } catch {
        /* ignore */
      }
      // Não relançar: evita reexecuções infinitas do trigger por token inválido, etc.
    }
    try {
      await processIntegrationsOnDenunciaCriada(denunciaId, {
        smtpUrl: EMAIL_SMTP_URL.value(),
        fromHeader: EMAIL_FROM.value(),
      });
    } catch (ie: unknown) {
      const im = ie instanceof Error ? ie.message : String(ie);
      logger.warn("processIntegrationsOnDenunciaCriada falhou (não bloqueia)", { denunciaId, im });
    }
    try {
      await processDenunciaEmailNotification(db, denunciaId, {
        smtpUrl: EMAIL_SMTP_URL.value(),
        fromHeader: EMAIL_FROM.value(),
        publicAppBaseUrl: PUBLIC_APP_BASE_URL.value(),
      });
    } catch (mailErr: unknown) {
      const mm = mailErr instanceof Error ? mailErr.message : String(mailErr);
      logger.error("onDenunciaCreated email falhou (não bloqueia)", { denunciaId, mm });
    }
    try {
      const created = event.data?.data();
      const empresaId = String(created?.empresaId ?? "").trim();
      const protocolo = String(created?.protocolo ?? "").trim();
      const msg = String(created?.mensagem ?? "").trim();
      const preview = msg.slice(0, 120);
      if (empresaId) {
        await notifyTenantAdminsPush({
          empresaId,
          title: "Nova denúncia recebida",
          body: preview
            ? `${protocolo ? `Protocolo ${protocolo} — ` : ""}${preview}${preview.length >= 120 ? "…" : ""}`
            : protocolo
              ? `Protocolo ${protocolo}`
              : "Abra o painel para ver os detalhes.",
          data: { kind: "denuncia", denunciaId },
        });
      }
    } catch (pushErr: unknown) {
      const pm = pushErr instanceof Error ? pushErr.message : String(pushErr);
      logger.warn("onDenunciaCreated push falhou (não bloqueia)", { denunciaId, pm });
    }
  },
);

/**
 * Webhooks / e-mail crítico (não bloqueia gravação da denúncia se falhar).
 */
export const onDenunciaUpdatedIntegracoes = onDocumentUpdated(
  { document: "denuncias/{denunciaId}", region: "southamerica-east1" },
  async (event) => {
    const denunciaId = event.params.denunciaId as string;
    try {
      const before = event.data?.before.data();
      const after = event.data?.after.data();
      await processIntegrationsOnDenunciaAtualizada(denunciaId, before, after);
    } catch (e: unknown) {
      const msg = e instanceof Error ? e.message : String(e);
      logger.warn("onDenunciaUpdatedIntegracoes falhou", { denunciaId, msg });
    }
  },
);

/**
 * Nova sessão de apoio psicológico: avisa apenas números em `empresas.whatsappNotificacaoPsico`.
 */
export const onPsicoSessaoCreatedWhatsapp = onDocumentCreated(
  {
    document: "psico_sessoes/{sessionId}",
    secrets: [
      WHATSAPP_TOKEN,
      WHATSAPP_PHONE_NUMBER_ID,
      EMAIL_SMTP_URL,
      EMAIL_FROM,
      PUBLIC_APP_BASE_URL,
    ],
  },
  async (event) => {
    const sessionId = event.params.sessionId as string;
    try {
      const sessSnap = await db.collection("psico_sessoes").doc(sessionId).get();
      const empresaId = String(sessSnap.data()?.empresaId ?? "").trim();
      const apiVersion = process.env.WHATSAPP_API_VERSION?.trim() || "v21.0";
      const waEnv = await resolveWhatsappEnvForEmpresa(db, empresaId, {
        token: WHATSAPP_TOKEN.value(),
        phoneId: WHATSAPP_PHONE_NUMBER_ID.value(),
        apiVersion,
      });
      if (!waEnv) {
        logger.warn("onPsicoSessaoCreatedWhatsapp: sem credenciais WhatsApp", { sessionId, empresaId });
        return;
      }
      const service = createPsicoNotificationService(db, waEnv);
      await service.processNovaSessao(sessionId);
    } catch (e: unknown) {
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("onPsicoSessaoCreatedWhatsapp falhou", { sessionId, msg });
    }
    try {
      await processPsicoNovaSessaoEmail(db, sessionId, {
        smtpUrl: EMAIL_SMTP_URL.value(),
        fromHeader: EMAIL_FROM.value(),
        publicAppBaseUrl: PUBLIC_APP_BASE_URL.value(),
      });
    } catch (mailErr: unknown) {
      const mm = mailErr instanceof Error ? mailErr.message : String(mailErr);
      logger.error("onPsicoSessaoCreated email falhou (não bloqueia)", { sessionId, mm });
    }
    try {
      const sd = event.data?.data();
      const empresaId = String(sd?.empresaId ?? "").trim();
      const protocolo = String(sd?.protocolo ?? "").trim();
      if (empresaId) {
        await notifyTenantAdminsPush({
          empresaId,
          title: "Nova conversa — apoio psicológico",
          body: protocolo ? `Protocolo ${protocolo}` : "Sessão anônima aguardando atendimento.",
          data: { kind: "psico_sessao", sessionId },
        });
      }
    } catch (pushErr: unknown) {
      const pm = pushErr instanceof Error ? pushErr.message : String(pushErr);
      logger.warn("onPsicoSessaoCreated push falhou (não bloqueia)", { sessionId, pm });
    }
  },
);

/**
 * Nova mensagem do visitante no chat humano: e-mail com prévia + link do painel.
 */
export const onPsicoMensagemCreatedEmail = onDocumentCreated(
  {
    document: "psico_sessoes/{sessionId}/mensagens/{msgId}",
    region: "southamerica-east1",
    secrets: [EMAIL_SMTP_URL, EMAIL_FROM, PUBLIC_APP_BASE_URL],
  },
  async (event) => {
    const sessionId = event.params.sessionId as string;
    const msgId = event.params.msgId as string;
    try {
      await processPsicoNovaMensagemVisitanteEmail(db, sessionId, msgId, {
        smtpUrl: EMAIL_SMTP_URL.value(),
        fromHeader: EMAIL_FROM.value(),
        publicAppBaseUrl: PUBLIC_APP_BASE_URL.value(),
      });
    } catch (e: unknown) {
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("onPsicoMensagemCreatedEmail falhou", { sessionId, msgId, msg });
    }
    try {
      await notifyPsicoVisitanteMensagemPushIfEligible(db, sessionId, msgId);
    } catch (pushErr: unknown) {
      const pm = pushErr instanceof Error ? pushErr.message : String(pushErr);
      logger.warn("onPsicoMensagemCreated push falhou (não bloqueia)", { sessionId, msgId, pm });
    }
  },
);

/**
 * Primeira mensagem (autor sistema) com prazo de resposta humana e tom acolhedor.
 */
export const onPsicoSessaoCreatedBoasVindas = onDocumentCreated(
  { document: "psico_sessoes/{sessionId}", region: "southamerica-east1" },
  async (event) => {
    const sessionId = event.params.sessionId as string;
    try {
      await seedBoasVindasPsico(db, sessionId);
    } catch (e: unknown) {
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("onPsicoSessaoCreatedBoasVindas falhou", { sessionId, msg });
    }
  },
);

interface ReenviarPayload {
  denunciaId?: string;
  force?: boolean;
}

/**
 * Reprocessamento manual (admin autenticado com doc `usuarios_admin`).
 */
export const reenviarNotificacaoDenuncia = onCall(
  {
    invoker: "public",
    secrets: [WHATSAPP_TOKEN, WHATSAPP_PHONE_NUMBER_ID],
  },
  async (request) => {
    if (!request.auth?.uid) {
      throw new HttpsError("unauthenticated", "Login obrigatório.");
    }

    const data = request.data as ReenviarPayload;
    const denunciaId = data.denunciaId?.trim();
    if (!denunciaId) {
      throw new HttpsError("invalid-argument", "denunciaId é obrigatório.");
    }

    const uid = request.auth.uid;
    const adminSnap = await db.collection("usuarios_admin").doc(uid).get();
    if (!adminSnap.exists) {
      throw new HttpsError("permission-denied", "Usuário sem cadastro administrativo.");
    }
    const adminData = adminSnap.data() as {
      ativo?: boolean;
      empresaId?: string;
      empresaIds?: string[];
    };
    if (adminData.ativo !== true) {
      throw new HttpsError("permission-denied", "Usuário inativo.");
    }

    const denSnap = await db.collection("denuncias").doc(denunciaId).get();
    if (!denSnap.exists) {
      throw new HttpsError("not-found", "Denúncia não encontrada.");
    }
    const empresaId = (denSnap.data()?.empresaId as string | undefined)?.trim();
    if (!empresaId) {
      throw new HttpsError("failed-precondition", "Denúncia sem empresaId.");
    }

    const eid = typeof adminData.empresaId === "string" ? adminData.empresaId.trim() : "";
    const allowed =
      (eid !== "" && eid === empresaId) ||
      (eid === "" && Array.isArray(adminData.empresaIds) && adminData.empresaIds.includes(empresaId));
    if (!allowed) {
      throw new HttpsError("permission-denied", "Sem permissão para esta empresa.");
    }

    const apiVersion = process.env.WHATSAPP_API_VERSION?.trim() || "v21.0";
    const waEnv = await resolveWhatsappEnvForEmpresa(db, empresaId, {
      token: WHATSAPP_TOKEN.value(),
      phoneId: WHATSAPP_PHONE_NUMBER_ID.value(),
      apiVersion,
    });
    if (!waEnv) {
      throw new HttpsError(
        "failed-precondition",
        "WhatsApp Cloud API não configurada para esta empresa (Configuração) nem segredos globais.",
      );
    }
    const service = createDenunciaNotificationService(db, waEnv);

    await assertRateLimit(db, "reenviar_alerta", `${uid}_${denunciaId}`);

    const force = data.force === true;
    await service.processDenunciaNotification(denunciaId, { force });

    return { ok: true, denunciaId, force };
  },
);

/**
 * Salva ou remove credenciais da WhatsApp Cloud API **da empresa** (Meta cobra a conta WABA do cliente).
 */
export const salvarWhatsappCloudApiEmpresa = onCall(
  { invoker: "public" },
  async (request) => {
    if (!request.auth?.uid) {
      throw new HttpsError("unauthenticated", "Login obrigatório.");
    }
    const data = request.data as SalvarWhatsappCloudApiPayload;
    return executarSalvarWhatsappCloudApi(db, request.auth.uid, data);
  },
);

/**
 * Reenvio manual do e-mail de alerta da denúncia (mesma checagem de permissão que o WhatsApp).
 */
export const reenviarEmailDenuncia = onCall(
  {
    invoker: "public",
    secrets: [EMAIL_SMTP_URL, EMAIL_FROM, PUBLIC_APP_BASE_URL],
  },
  async (request) => {
    if (!request.auth?.uid) {
      throw new HttpsError("unauthenticated", "Login obrigatório.");
    }

    const data = request.data as ReenviarPayload;
    const denunciaId = data.denunciaId?.trim();
    if (!denunciaId) {
      throw new HttpsError("invalid-argument", "denunciaId é obrigatório.");
    }

    const uid = request.auth.uid;
    const adminSnap = await db.collection("usuarios_admin").doc(uid).get();
    if (!adminSnap.exists) {
      throw new HttpsError("permission-denied", "Usuário sem cadastro administrativo.");
    }
    const adminData = adminSnap.data() as {
      ativo?: boolean;
      empresaId?: string;
      empresaIds?: string[];
    };
    if (adminData.ativo !== true) {
      throw new HttpsError("permission-denied", "Usuário inativo.");
    }

    const denSnap = await db.collection("denuncias").doc(denunciaId).get();
    if (!denSnap.exists) {
      throw new HttpsError("not-found", "Denúncia não encontrada.");
    }
    const empresaId = (denSnap.data()?.empresaId as string | undefined)?.trim();
    if (!empresaId) {
      throw new HttpsError("failed-precondition", "Denúncia sem empresaId.");
    }

    const eid = typeof adminData.empresaId === "string" ? adminData.empresaId.trim() : "";
    const allowed =
      (eid !== "" && eid === empresaId) ||
      (eid === "" && Array.isArray(adminData.empresaIds) && adminData.empresaIds.includes(empresaId));
    if (!allowed) {
      throw new HttpsError("permission-denied", "Sem permissão para esta empresa.");
    }

    const force = data.force === true;
    await processDenunciaEmailNotification(
      db,
      denunciaId,
      {
        smtpUrl: EMAIL_SMTP_URL.value(),
        fromHeader: EMAIL_FROM.value(),
        publicAppBaseUrl: PUBLIC_APP_BASE_URL.value(),
        logOrigem: "manual",
      },
      { force },
    );

    return { ok: true, denunciaId, force };
  },
);

/**
 * Fluxo público (sem login): após criar a denúncia, prepara PUT assinado no Storage no path
 * `denuncias/{empresaId}/{denunciaId}.{ext}` — empresaId vem só do Firestore.
 * Não altera storage.rules; o app ainda pode usar upload direto até a migração.
 */
// Sem enforceAppCheck: fluxo público sem login; em dev o Web muitas vezes não tem
// APP_CHECK_RECAPTCHA_SITE_KEY — com enforceAppCheck a callable falha como Unauthenticated.
// Proteção: invoker público + lógica nas funções + Firestore/Storage.
export const verificarLimiteDenunciaPublica = onCall(
  { invoker: "public", region: "southamerica-east1" },
  async (request) => {
    assertCriticalAppCheck(request);
    try {
      const data = request.data as VerificarLimiteDenunciaPayload;
      return await executarVerificarLimiteDenunciaPublica(db, data, callableClientIp(request));
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("verificarLimiteDenunciaPublica", { msg });
      throw new HttpsError("internal", "Falha na verificação de limite.");
    }
  },
);

export const prepararUploadAnexoDenuncia = onCall(
  { invoker: "public" },
  async (request) => {
    assertCriticalAppCheck(request);
    try {
      const data = request.data as PrepararUploadAnexoPayload;
      return await executarPrepararUploadAnexoDenuncia(db, data);
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("prepararUploadAnexoDenuncia: erro não tratado", { msg });
      throw new HttpsError(
        "internal",
        `prepararUploadAnexoDenuncia: ${msg}`.slice(0, 500),
      );
    }
  },
);

/**
 * Após PUT na signed URL: valida objeto no Storage e devolve `imagemUrl` permanente (token Firebase).
 */
export const confirmarUploadAnexoDenuncia = onCall(
  { invoker: "public" },
  async (request) => {
    try {
      const data = request.data as ConfirmarUploadAnexoPayload;
      return await executarConfirmarUploadAnexoDenuncia(db, data);
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("confirmarUploadAnexoDenuncia: erro não tratado", { msg });
      throw new HttpsError(
        "internal",
        `confirmarUploadAnexoDenuncia: ${msg}`.slice(0, 500),
      );
    }
  },
);

/**
 * Acompanhamento anônimo: protocolo + PIN (hash no Firestore). Sem listagem.
 */
export const consultarAcompanhamentoDenuncia = onCall(
  { invoker: "public" },
  async (request) => {
    assertCriticalAppCheck(request);
    try {
      const data = request.data as ConsultarAcompanhamentoPayload;
      await assertRateLimit(
        db,
        "psico_pin",
        `${data.protocolo ?? ""}_${callableClientIp(request)}`,
      );
      return await executarConsultarAcompanhamentoDenuncia(db, data);
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("consultarAcompanhamentoDenuncia: erro não tratado", { msg });
      throw new HttpsError(
        "internal",
        `consultarAcompanhamentoDenuncia: ${msg}`.slice(0, 500),
      );
    }
  },
);

/** Cria sessão de apoio psicológico (PIN gerado no servidor). */
export const criarPsicoSessaoPublica = onCall(
  { invoker: "public", region: "southamerica-east1" },
  async (request) => {
    assertCriticalAppCheck(request);
    try {
      const data = request.data as CriarPsicoSessaoPublicaPayload;
      return await executarCriarPsicoSessaoPublica(db, data, callableClientIp(request));
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("criarPsicoSessaoPublica", { msg });
      throw new HttpsError("internal", "Falha ao abrir sessão de apoio.");
    }
  },
);

/** Chat visitante: estado, mensagens e envio via token de acesso (sem leitura direta no Firestore). */
export const psicoChatVisitante = onCall(
  { invoker: "public", region: "southamerica-east1" },
  async (request) => {
    assertCriticalAppCheck(request);
    try {
      const data = request.data as PsicoChatVisitantePayload;
      return await executarPsicoChatVisitante(db, data, callableClientIp(request));
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("psicoChatVisitante", { msg });
      throw new HttpsError("internal", "Falha no chat de apoio.");
    }
  },
);

/** Retorno anônimo à conversa de apoio psicológico (protocolo + PIN). */
export const retornoPsicoSessao = onCall(
  { invoker: "public" },
  async (request) => {
    assertCriticalAppCheck(request);
    try {
      const data = request.data as RetornoPsicoSessaoPayload;
      return await executarRetornoPsicoSessao(db, data, callableClientIp(request));
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("retornoPsicoSessao: erro não tratado", { msg });
      throw new HttpsError("internal", `retornoPsicoSessao: ${msg}`.slice(0, 500));
    }
  },
);

/** Resposta do assistente de IA no chat de apoio (Gemini). Requer segredo GEMINI_API_KEY. */
export const psicoIaResponder = onCall(
  {
    invoker: "public",
    region: "southamerica-east1",
    secrets: [GEMINI_API_KEY],
  },
  async (request) => {
    assertCriticalAppCheck(request);
    try {
      const key = GEMINI_API_KEY.value();
      const data = request.data as PsicoIaResponderPayload;
      const sid = data.sessionId?.trim() ?? "";
      if (sid) {
        await assertRateLimit(db, "psico_ia", `${sid}_${callableClientIp(request)}`);
      }
      return await executarPsicoIaResponder(db, key, data);
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("psicoIaResponder: erro não tratado", { msg });
      throw new HttpsError("internal", `psicoIaResponder: ${msg}`.slice(0, 500));
    }
  },
);

/** Dono (`masterpalm26@gmail.com`): cria Auth + empresa (opcional) + `usuarios_admin`. */
export const criarUsuarioAdminPeloDono = onCall(
  { invoker: "public" },
  async (request) => {
    const email = request.auth?.token.email;
    if (!email) {
      throw new HttpsError("unauthenticated", "Login obrigatório com e-mail.");
    }
    assertCriticalAppCheck(request);
    try {
      const data = request.data as CriarUsuarioAdminPeloDonoPayload;
      return await executarCriarUsuarioAdminPeloDono(db, admin.auth(), email, data);
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("criarUsuarioAdminPeloDono: erro não tratado", { msg });
      throw new HttpsError("internal", "Falha ao criar usuário. Tente novamente.");
    }
  },
);

/** Cadastro público: cria `empresas/{auto}` + `usuarios_admin` (sem convite nem secret de empresa). */
export const registrarUsuarioAdminCipa = onCall(
  { invoker: "public", region: "southamerica-east1" },
  async (request) => {
    if (!request.auth?.uid) {
      throw new HttpsError("unauthenticated", "Faça login ou conclua o cadastro de e-mail antes.");
    }
    assertCriticalAppCheck(request);
    try {
      await assertRateLimit(db, "registrar_admin", `${request.auth.uid}_${callableClientIp(request)}`);
      const data = request.data as RegistrarUsuarioAdminPayload;
      return await executarRegistrarUsuarioAdminCipa(db, request.auth.uid, data);
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("registrarUsuarioAdminCipa: erro não tratado", { msg });
      throw new HttpsError("internal", "Falha ao concluir cadastro. Tente novamente.");
    }
  },
);

/** Primeiro login: escolha de plano após cadastro sem plano na tela de registro. */
export const concluirOnboardingPlanoSaas = onCall(
  { invoker: "public", region: "southamerica-east1" },
  async (request) => {
    if (!request.auth?.uid) {
      throw new HttpsError("unauthenticated", "Login obrigatório.");
    }
    assertCriticalAppCheck(request);
    try {
      const data = request.data as ConcluirOnboardingPlanoPayload;
      return await executarConcluirOnboardingPlanoSaas(db, request.auth.uid, data);
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("concluirOnboardingPlanoSaas", { msg });
      throw new HttpsError("internal", "Não foi possível salvar o plano.");
    }
  },
);

/** Cancela renovação futura; acesso até o fim da vigência atual. Na garantia de 7 dias (1º Pro), reembolso integral. */
export const cancelarRenovacaoSaas = onCall(
  {
    invoker: "public",
    region: "southamerica-east1",
    secrets: [MERCADOPAGO_SAAS_ACCESS_TOKEN],
  },
  async (request) => {
    if (!request.auth?.uid) {
      throw new HttpsError("unauthenticated", "Login obrigatório.");
    }
    assertCriticalAppCheck(request);
    try {
      return await executarCancelarRenovacaoSaas(db, MERCADOPAGO_SAAS_ACCESS_TOKEN.value(), request.auth.uid);
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("cancelarRenovacaoSaas", { msg });
      throw new HttpsError("internal", "Não foi possível cancelar a renovação.");
    }
  },
);

/** Checkout Mercado Pago — assinatura SaaS (planos MasterPalm / unidade adicional). */
export const criarCheckoutSaas = onCall(
  {
    invoker: "public",
    region: "southamerica-east1",
    secrets: [MERCADOPAGO_SAAS_ACCESS_TOKEN],
  },
  async (request) => {
    if (!request.auth?.uid) {
      throw new HttpsError("unauthenticated", "Login obrigatório.");
    }
    assertCriticalAppCheck(request);
    const projectId = process.env.GCLOUD_PROJECT ?? process.env.GCP_PROJECT ?? "";
    const webhookNotificationUrl =
      projectId !== ""
        ? `https://southamerica-east1-${projectId}.cloudfunctions.net/mercadopagoWebhookSaas`
        : "";
    if (!webhookNotificationUrl) {
      throw new HttpsError("failed-precondition", "Projeto sem GCLOUD_PROJECT.");
    }
    try {
      await assertRateLimit(db, "checkout_saas", `${request.auth.uid}_${callableClientIp(request)}`);
      const data = request.data as CriarCheckoutSaasPayload;
      return await executarCriarCheckoutSaas(
        db,
        MERCADOPAGO_SAAS_ACCESS_TOKEN.value(),
        webhookNotificationUrl,
        request.auth.uid,
        data,
      );
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("criarCheckoutSaas", { msg });
      throw new HttpsError("internal", "Não foi possível iniciar o checkout.");
    }
  },
);

/** Reprocessa pagamento SaaS no Mercado Pago (admin/dono). */
export const reconciliarPagamentoSaas = onCall(
  {
    invoker: "public",
    region: "southamerica-east1",
    secrets: [MERCADOPAGO_SAAS_ACCESS_TOKEN],
  },
  async (request) => {
    if (!request.auth?.uid) {
      throw new HttpsError("unauthenticated", "Login obrigatório.");
    }
    assertCriticalAppCheck(request);
    try {
      const data = request.data as ReconciliarPagamentoSaasPayload;
      return await executarReconciliarPagamentoSaas(
        db,
        MERCADOPAGO_SAAS_ACCESS_TOKEN.value(),
        request.auth.uid,
        data,
      );
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("reconciliarPagamentoSaas", { msg });
      throw new HttpsError("internal", "Falha ao reconciliar pagamento.");
    }
  },
);

/** Expira assinaturas Pro com `assinaturaExpiraEm` no passado. */
export const expirarAssinaturasSaasDiario = onSchedule(
  {
    schedule: "0 6 * * *",
    timeZone: "America/Sao_Paulo",
    region: "southamerica-east1",
  },
  async () => {
    await executarExpirarAssinaturasSaas(db);
  },
);

/** Webhook Mercado Pago — confirma pagamentos de assinatura SaaS (metadata saasEmpresaId). */
export const mercadopagoWebhookSaas = onRequest(
  {
    invoker: "public",
    region: "southamerica-east1",
    secrets: [MERCADOPAGO_SAAS_ACCESS_TOKEN],
  },
  criarHandlerWebhookSaas(
    db,
    () => MERCADOPAGO_SAAS_ACCESS_TOKEN.value(),
    () => MERCADOPAGO_SAAS_WEBHOOK_SECRET.value(),
  ),
);

/** Espelha plano/trial do `usuarios_admin` em `empresas.saasBilling` (tenants criados antes desta versão). */
export const espelharSaasBillingLegado = onCall(
  { invoker: "public", region: "southamerica-east1" },
  async (request) => {
    if (!request.auth?.uid) {
      throw new HttpsError("unauthenticated", "Login obrigatório.");
    }
    assertCriticalAppCheck(request);
    try {
      return await executarEspelharSaasBillingLegado(db, request.auth.uid);
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("espelharSaasBillingLegado", { msg });
      throw new HttpsError("internal", "Falha ao sincronizar assinatura.");
    }
  },
);

/** Agregação diária de compliance (coorte por dia civil America/SaoPaulo na data de criação). */
export const onDenunciaCreatedComplianceMetricas = onDocumentCreated(
  { document: "denuncias/{denunciaId}", region: "southamerica-east1" },
  async (event) => {
    const data = event.data?.data();
    if (!data) return;
    try {
      await applyDenunciaCreate(db, data as Record<string, unknown>);
    } catch (e: unknown) {
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("onDenunciaCreatedComplianceMetricas", { msg });
    }
  },
);

export const onDenunciaUpdatedComplianceMetricas = onDocumentUpdated(
  { document: "denuncias/{denunciaId}", region: "southamerica-east1" },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!after) return;
    try {
      await applyDenunciaUpdate(
        db,
        (before ?? {}) as Record<string, unknown>,
        after as Record<string, unknown>,
      );
    } catch (e: unknown) {
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("onDenunciaUpdatedComplianceMetricas", { msg });
    }
  },
);

export const onDenunciaDeletedComplianceMetricas = onDocumentDeleted(
  { document: "denuncias/{denunciaId}", region: "southamerica-east1" },
  async (event) => {
    const data = event.data?.data();
    if (!data) return;
    try {
      await applyDenunciaDelete(db, data as Record<string, unknown>);
    } catch (e: unknown) {
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("onDenunciaDeletedComplianceMetricas", { msg });
    }
  },
);

/** Rebuild idempotente dos documentos diários (admin / dono MasterPalm). */
export const rebuildComplianceMetricasDiarias = onCall(
  { invoker: "public", region: "southamerica-east1" },
  async (request) => {
    try {
      const data = request.data as RebuildComplianceMetricasPayload;
      return await executarRebuildComplianceMetricasDiarias(db, request, data);
    } catch (e: unknown) {
      if (e instanceof HttpsError) throw e;
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("rebuildComplianceMetricasDiarias", { msg });
      throw new HttpsError("internal", `rebuildComplianceMetricasDiarias: ${msg}`.slice(0, 500));
    }
  },
);

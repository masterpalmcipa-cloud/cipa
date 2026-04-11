import * as admin from "firebase-admin";
import type { Firestore } from "firebase-admin/firestore";

import { buildAlertMessage } from "./denuncia_notification_service";
import { sendSmtpMail, tryCreateSmtpTransport } from "./email_transport";
import { FirestoreRepository } from "../repositories/firestore_repository";
import type { EmpresaDoc } from "../types/firestore_docs";
import { logger } from "../utils/logger";
import { ensureIntegracaoJobOnce } from "../utils/integracao_job_once";

const MAX_EMAILS_DENUNCIA = 5;
const MAX_EMAILS_PSICO = 3;

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/i;

export interface EmailSecretsConfig {
  smtpUrl: string;
  fromHeader: string;
  publicAppBaseUrl: string;
  /** Para rastreio em `logs_envio.payload` (trigger vs reenvio manual). */
  logOrigem?: "automatico" | "manual";
}

export interface ProcessDenunciaEmailOptions {
  /** Ignora idempotência por log de sucesso (reenvio manual). */
  force?: boolean;
}

function escapeHtml(s: string): string {
  return s
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function truncatePlain(s: string, max: number): string {
  const t = String(s ?? "").trim();
  if (t.length <= max) return t;
  return `${t.slice(0, max - 1)}…`;
}

function parseEmailList(raw: unknown, max: number): string[] {
  if (!Array.isArray(raw)) return [];
  const out: string[] = [];
  for (const x of raw) {
    const e = String(x ?? "")
      .trim()
      .toLowerCase();
    if (e && EMAIL_RE.test(e)) out.push(e);
    if (out.length >= max) break;
  }
  return out;
}

function resolvePublicBase(empresa: EmpresaDoc, secretBase: string): string {
  const custom = String(empresa.publicBaseUrlForEmails ?? "")
    .trim()
    .replace(/\/+$/, "");
  if (custom.startsWith("http://") || custom.startsWith("https://")) {
    return custom;
  }
  const s = String(secretBase ?? "")
    .trim()
    .replace(/\/+$/, "");
  if (s.startsWith("http://") || s.startsWith("https://")) {
    return s;
  }
  return "";
}

/**
 * Após nova denúncia: e-mail com texto alinhado ao WhatsApp + link do painel.
 */
export async function processDenunciaEmailNotification(
  db: Firestore,
  denunciaId: string,
  cfg: EmailSecretsConfig,
  opts?: ProcessDenunciaEmailOptions,
): Promise<void> {
  const repo = new FirestoreRepository(db);
  const smtpUrl = String(cfg.smtpUrl ?? "").trim();
  const fromHeader = String(cfg.fromHeader ?? "").trim();

  const snap = await repo.getDenuncia(denunciaId);
  if (!snap) {
    logger.warn("email denúncia: documento não encontrado", { denunciaId });
    return;
  }

  const denuncia = snap.data;
  const empresaId = String(denuncia.empresaId ?? "").trim();
  if (!empresaId) return;

  if (!opts?.force && (await repo.hasSuccessfulEmailLog(denunciaId))) {
    logger.info("email denúncia: idempotência — já enviado", { denunciaId });
    return;
  }

  if (!smtpUrl || !fromHeader) {
    await repo.updateDenunciaEmailNotificationStatus(denunciaId, {
      status: "omitido",
      erro: "SMTP não configurado (segredos EMAIL_SMTP_URL / EMAIL_FROM).",
      enviadoEm: null,
    });
    return;
  }

  const emp = await repo.getEmpresa(empresaId);
  if (!emp) {
    await repo.updateDenunciaEmailNotificationStatus(denunciaId, {
      status: "erro",
      erro: "Empresa não encontrada.",
      enviadoEm: null,
    });
    return;
  }

  const empresa = emp.data;
  if (empresa.ativo === false) {
    await repo.updateDenunciaEmailNotificationStatus(denunciaId, {
      status: "omitido",
      erro: "Empresa inativa.",
      enviadoEm: null,
    });
    return;
  }

  const destinos = parseEmailList(empresa.emailsNotificacaoDenuncias, MAX_EMAILS_DENUNCIA);
  if (destinos.length === 0) {
    await repo.updateDenunciaEmailNotificationStatus(denunciaId, {
      status: "omitido",
      erro: null,
      enviadoEm: null,
    });
    return;
  }

  const base = resolvePublicBase(empresa, cfg.publicAppBaseUrl);
  const linkPainel = base ? `${base}/admin/denuncias/${denunciaId}` : "(configure PUBLIC_APP_BASE_URL ou URL base na empresa)";
  const protocolo = String(denuncia.protocolo ?? "—");
  const nomeEmp = String(empresa.nome ?? "").trim() || "Empresa";
  const alertaTexto = buildAlertMessage(empresa, denuncia);
  const preview = truncatePlain(denuncia.mensagem ?? "", 480);

  const subject = `[CIPA] Nova denúncia ${protocolo} — ${nomeEmp}`;
  const textBody = [
    alertaTexto,
    "",
    "—",
    "Prévia do relato:",
    preview,
    "",
    `Abrir no painel: ${linkPainel}`,
  ].join("\n");

  const htmlBody = [
    `<p><strong>Nova denúncia</strong> — ${escapeHtml(nomeEmp)}</p>`,
    `<p><strong>Protocolo:</strong> ${escapeHtml(protocolo)}</p>`,
    `<p><strong>Prévia do relato:</strong></p>`,
    `<pre style="white-space:pre-wrap;font-family:sans-serif;font-size:14px">${escapeHtml(preview)}</pre>`,
    base
      ? `<p><a href="${escapeHtml(linkPainel)}">Abrir denúncia no painel</a></p>`
      : `<p><em>Configure a URL pública do app para gerar o link automático.</em></p>`,
  ].join("");

  const built = tryCreateSmtpTransport(smtpUrl);
  if (!built.ok) {
    await repo.updateDenunciaEmailNotificationStatus(denunciaId, {
      status: "erro",
      erro: `SMTP inválido: ${built.error}`.slice(0, 1000),
      enviadoEm: null,
    });
    return;
  }
  const transporter = built.transporter;
  const logOrigem = cfg.logOrigem ?? "automatico";

  const failures: string[] = [];
  let okCount = 0;

  for (let i = 0; i < destinos.length; i++) {
    const to = destinos[i]!;
    try {
      const { messageId } = await sendSmtpMail({
        transporter,
        from: fromHeader,
        to,
        subject,
        text: textBody,
        html: htmlBody,
      });
      await repo.createLogEnvio({
        denunciaId,
        empresaId,
        canal: "email",
        payload: {
          toSuffix: to.split("@")[0]?.slice(0, 3) ?? "?",
          messageId: messageId ?? null,
          destinoIndex: i,
          totalDestinos: destinos.length,
          tipo: "denuncia",
          origem: logOrigem,
        },
        status: "sucesso",
        resposta: "enviado",
      });
      okCount++;
    } catch (err: unknown) {
      const msg = err instanceof Error ? err.message : String(err);
      failures.push(`${to}: ${msg}`);
      await repo.createLogEnvio({
        denunciaId,
        empresaId,
        canal: "email",
        payload: { to, destinoIndex: i, tipo: "denuncia", origem: logOrigem },
        status: "erro",
        resposta: msg.slice(0, 8000),
      });
    }
  }

  if (failures.length === 0) {
    await repo.updateDenunciaEmailNotificationStatus(denunciaId, {
      status: "enviado",
      erro: null,
      enviadoEm: admin.firestore.Timestamp.now(),
    });
    logger.info("email denúncia: enviado", { denunciaId, destinos: destinos.length });
  } else if (okCount === 0) {
    await repo.updateDenunciaEmailNotificationStatus(denunciaId, {
      status: "erro",
      erro: failures.join("; ").slice(0, 1000),
      enviadoEm: null,
    });
  } else {
    await repo.updateDenunciaEmailNotificationStatus(denunciaId, {
      status: "erro",
      erro: `Envio parcial (${okCount}/${destinos.length}). ${failures.join("; ")}`.slice(0, 1000),
      enviadoEm: admin.firestore.Timestamp.now(),
    });
  }
}

/**
 * Nova sessão psico: aviso por e-mail (lista emailsNotificacaoPsico).
 */
export async function processPsicoNovaSessaoEmail(
  db: Firestore,
  sessionId: string,
  cfg: EmailSecretsConfig,
): Promise<void> {
  const smtpUrl = String(cfg.smtpUrl ?? "").trim();
  const fromHeader = String(cfg.fromHeader ?? "").trim();
  if (!smtpUrl || !fromHeader) {
    logger.info("email psico sessão: SMTP omitido", { sessionId });
    return;
  }

  const sessRef = db.collection("psico_sessoes").doc(sessionId);
  const sessSnap = await sessRef.get();
  if (!sessSnap.exists) return;
  const sd = sessSnap.data() as { empresaId?: string; empresaSlug?: string; protocolo?: string };
  const empresaId = String(sd.empresaId ?? "").trim();
  if (!empresaId) return;

  const repo = new FirestoreRepository(db);
  const emp = await repo.getEmpresa(empresaId);
  if (!emp) return;
  const empresa = emp.data;
  if (empresa.ativo === false) return;

  const destinos = parseEmailList(empresa.emailsNotificacaoPsico, MAX_EMAILS_PSICO);
  if (destinos.length === 0) return;

  const builtSessao = tryCreateSmtpTransport(smtpUrl);
  if (!builtSessao.ok) {
    logger.error("email psico sessão: transporte inválido", { sessionId, msg: builtSessao.error });
    return;
  }

  const idemSessaoKey = `psico_email_nova_sessao_${sessionId}`;
  if (!(await ensureIntegracaoJobOnce(db, idemSessaoKey, { sessionId, empresaId, tipo: "psico_email_nova_sessao" }))) {
    logger.info("email psico sessão: idempotência — job já registrado", { sessionId });
    return;
  }

  const base = resolvePublicBase(empresa, cfg.publicAppBaseUrl);
  const slug = String(sd.empresaSlug ?? "").trim() || "—";
  const protocolo = String(sd.protocolo ?? "—");
  const nomeEmp = String(empresa.nome ?? "").trim() || "Empresa";
  const linkPainel = base ? `${base}/admin/apoio-psico/${sessionId}` : "";

  const subject = `[CIPA] Nova sessão — apoio psicológico (${nomeEmp})`;
  const textBody = [
    "Nova sessão de apoio psicológico (canal anônimo).",
    "",
    `Empresa: ${nomeEmp}`,
    `Protocolo: ${protocolo}`,
    `Slug público: ${slug}`,
    `ID sessão: ${sessionId}`,
    "",
    linkPainel ? `Abrir conversa no painel: ${linkPainel}` : "Configure PUBLIC_APP_BASE_URL ou URL base na empresa para o link.",
  ].join("\n");

  const htmlBody = [
    `<p><strong>Nova sessão</strong> — apoio psicológico</p>`,
    `<p><strong>Empresa:</strong> ${escapeHtml(nomeEmp)}</p>`,
    `<p><strong>Protocolo:</strong> ${escapeHtml(protocolo)}</p>`,
    linkPainel
      ? `<p><a href="${escapeHtml(linkPainel)}">Abrir conversa no painel</a></p>`
      : `<p><em>Configure a URL pública para o link.</em></p>`,
  ].join("");

  const transporter = builtSessao.transporter;

  const logDenunciaId = `psico_sessao:${sessionId}`;

  for (let i = 0; i < destinos.length; i++) {
    const to = destinos[i]!;
    try {
      await sendSmtpMail({
        transporter,
        from: fromHeader,
        to,
        subject,
        text: textBody,
        html: htmlBody,
      });
      await repo.createLogEnvio({
        denunciaId: logDenunciaId,
        empresaId,
        canal: "email",
        payload: {
          sessionId,
          tipo: "psico_nova_sessao",
          destinoIndex: i,
          totalDestinos: destinos.length,
          origem: "automatico",
        },
        status: "sucesso",
        resposta: "enviado",
      });
    } catch (err: unknown) {
      const msg = err instanceof Error ? err.message : String(err);
      await repo.createLogEnvio({
        denunciaId: logDenunciaId,
        empresaId,
        canal: "email",
        payload: { sessionId, to, tipo: "psico_nova_sessao", origem: "automatico" },
        status: "erro",
        resposta: msg.slice(0, 8000),
      });
      logger.error("email psico sessão: falha destino", { sessionId, msg });
    }
  }
}

/**
 * Nova mensagem do visitante no chat humano (não IA): notifica e-mails psico.
 */
export async function processPsicoNovaMensagemVisitanteEmail(
  db: Firestore,
  sessionId: string,
  msgId: string,
  cfg: EmailSecretsConfig,
): Promise<void> {
  const smtpUrl = String(cfg.smtpUrl ?? "").trim();
  const fromHeader = String(cfg.fromHeader ?? "").trim();
  if (!smtpUrl || !fromHeader) return;

  const msgRef = db.collection("psico_sessoes").doc(sessionId).collection("mensagens").doc(msgId);
  const msgSnap = await msgRef.get();
  if (!msgSnap.exists) return;

  const md = msgSnap.data() as { autor?: string; texto?: string; canal?: string };
  const autor = String(md.autor ?? "").toLowerCase();
  if (autor !== "denunciante") return;

  const canal = String(md.canal ?? "humano").toLowerCase();
  if (canal === "ia") return;

  const texto = String(md.texto ?? "").trim();
  if (!texto) return;

  const sessSnap = await db.collection("psico_sessoes").doc(sessionId).get();
  if (!sessSnap.exists) return;
  const sd = sessSnap.data() as { empresaId?: string; empresaSlug?: string; protocolo?: string; status?: string };
  if (String(sd.status ?? "") === "encerrada") return;

  const empresaId = String(sd.empresaId ?? "").trim();
  if (!empresaId) return;

  const repo = new FirestoreRepository(db);
  const emp = await repo.getEmpresa(empresaId);
  if (!emp) return;
  const empresa = emp.data;
  if (empresa.ativo === false) return;

  const destinos = parseEmailList(empresa.emailsNotificacaoPsico, MAX_EMAILS_PSICO);
  if (destinos.length === 0) return;

  const builtMsg = tryCreateSmtpTransport(smtpUrl);
  if (!builtMsg.ok) {
    logger.error("email psico msg: transporte inválido", { sessionId, msgId, msg: builtMsg.error });
    return;
  }

  const idemKey = `psico_email_msg_${sessionId}_${msgId}`;
  if (!(await ensureIntegracaoJobOnce(db, idemKey, { sessionId, msgId, empresaId, tipo: "psico_email_mensagem" }))) {
    logger.info("email psico msg: idempotência — job já registrado", { sessionId, msgId });
    return;
  }

  const base = resolvePublicBase(empresa, cfg.publicAppBaseUrl);
  const protocolo = String(sd.protocolo ?? "—");
  const nomeEmp = String(empresa.nome ?? "").trim() || "Empresa";
  const linkPainel = base ? `${base}/admin/apoio-psico/${sessionId}` : "";
  const preview = truncatePlain(texto, 400);

  const subject = `[CIPA] Nova mensagem no chat — ${protocolo}`;
  const textBody = [
    "O colaborador enviou uma nova mensagem no chat de apoio psicológico (atendimento humano).",
    "",
    `Empresa: ${nomeEmp}`,
    `Protocolo: ${protocolo}`,
    "",
    "Prévia:",
    preview,
    "",
    linkPainel ? `Abrir conversa: ${linkPainel}` : "Configure a URL pública para o link.",
  ].join("\n");

  const htmlBody = [
    `<p><strong>Nova mensagem</strong> no chat de apoio psicológico</p>`,
    `<p><strong>Empresa:</strong> ${escapeHtml(nomeEmp)} — <strong>Protocolo:</strong> ${escapeHtml(protocolo)}</p>`,
    `<p><strong>Prévia:</strong></p>`,
    `<pre style="white-space:pre-wrap;font-family:sans-serif;font-size:14px">${escapeHtml(preview)}</pre>`,
    linkPainel
      ? `<p><a href="${escapeHtml(linkPainel)}">Abrir conversa no painel</a></p>`
      : `<p><em>Configure a URL pública para o link.</em></p>`,
  ].join("");

  const transporter = builtMsg.transporter;

  const logDenunciaId = `psico_msg:${sessionId}:${msgId}`;

  for (let i = 0; i < destinos.length; i++) {
    const to = destinos[i]!;
    try {
      await sendSmtpMail({
        transporter,
        from: fromHeader,
        to,
        subject,
        text: textBody,
        html: htmlBody,
      });
      await repo.createLogEnvio({
        denunciaId: logDenunciaId,
        empresaId,
        canal: "email",
        payload: {
          sessionId,
          msgId,
          tipo: "psico_mensagem",
          destinoIndex: i,
          totalDestinos: destinos.length,
          origem: "automatico",
        },
        status: "sucesso",
        resposta: "enviado",
      });
    } catch (err: unknown) {
      const msg = err instanceof Error ? err.message : String(err);
      await repo.createLogEnvio({
        denunciaId: logDenunciaId,
        empresaId,
        canal: "email",
        payload: { sessionId, msgId, to, tipo: "psico_mensagem", origem: "automatico" },
        status: "erro",
        resposta: msg.slice(0, 8000),
      });
    }
  }
}

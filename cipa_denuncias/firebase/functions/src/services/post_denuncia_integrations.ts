import * as admin from "firebase-admin";
import * as crypto from "node:crypto";
import { logger } from "../utils/logger";
import { ensureIntegracaoJobOnce } from "../utils/integracao_job_once";
import { sendSmtpMail, tryCreateSmtpTransport } from "./email_transport";

const db = admin.firestore();

/** Mesma infraestrutura dos e-mails operacionais (`EMAIL_SMTP_URL` + `EMAIL_FROM`). */
export interface IntegracoesSmtpConfig {
  smtpUrl: string;
  fromHeader: string;
}

interface EmpresaIntegracoesDoc {
  emailsCriticos?: string[];
  palavrasChaveCriticas?: string[];
  emailCriticoAtivo?: boolean;
  webhookAtivo?: boolean;
  webhookUrl?: string;
  webhookSecret?: string;
  webhookEventos?: string[];
}

function isCritica(prioridade: string, mensagem: string, keys: string[]): boolean {
  if (prioridade === "alta") return true;
  const m = mensagem.toLowerCase();
  for (const k of keys) {
    const t = k.trim().toLowerCase();
    if (t.length > 0 && m.includes(t)) return true;
  }
  return false;
}

async function logIntegracao(
  empresaId: string,
  denunciaId: string,
  tipo: string,
  ok: boolean,
  detalhe: string,
): Promise<void> {
  try {
    await db.collection("integracao_logs").add({
      empresaId,
      denunciaId,
      tipo,
      ok,
      detalhe: detalhe.slice(0, 2000),
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
  } catch (e: unknown) {
    logger.warn("logIntegracao falhou", { e });
  }
}

export async function processIntegrationsOnDenunciaCriada(
  denunciaId: string,
  smtpCfg?: IntegracoesSmtpConfig | null,
): Promise<void> {
  const den = await db.collection("denuncias").doc(denunciaId).get();
  if (!den.exists) return;
  const d = den.data() as Record<string, unknown>;
  const empresaId = String(d.empresaId || "").trim();
  if (!empresaId) return;

  const integSnap = await db.collection("empresa_integracoes").doc(empresaId).get();
  const integ = (integSnap.data() || {}) as EmpresaIntegracoesDoc;
  const keys = integ.palavrasChaveCriticas || [];
  const prioridade = String(d.prioridade || "");
  const mensagem = String(d.mensagem || "");
  const critica = isCritica(prioridade, mensagem, keys);

  const jobBase = `${empresaId}_${denunciaId}`;

  if (integ.emailCriticoAtivo === true && critica) {
    const emails = (integ.emailsCriticos || []).map((x) => x.trim()).filter(Boolean);
    if (emails.length > 0) {
      const canRun = await ensureIntegracaoJobOnce(db, `${jobBase}_email_critico`, {
        empresaId,
        denunciaId,
        tipo: "email_critico",
      });
      if (canRun) {
        const smtpUrl = String(smtpCfg?.smtpUrl ?? "").trim();
        const fromHeader = String(smtpCfg?.fromHeader ?? "").trim();
        const protocolo = String(d.protocolo || "");
        const subject = `[CIPA] Denúncia crítica — ${protocolo}`;
        const text = `Nova denúncia com critério de alerta.\n\nProtocolo: ${protocolo}\nPrioridade: ${prioridade}\n\nRevise no painel admin.`;
        try {
          if (!smtpUrl || !fromHeader) {
            await logIntegracao(
              empresaId,
              denunciaId,
              "email_critico",
              false,
              "SMTP não configurado (segredos EMAIL_SMTP_URL / EMAIL_FROM nas Functions).",
            );
          } else {
            const built = tryCreateSmtpTransport(smtpUrl);
            if (!built.ok) {
              await logIntegracao(empresaId, denunciaId, "email_critico", false, `SMTP inválido: ${built.error}`);
            } else {
              await sendSmtpMail({
                transporter: built.transporter,
                from: fromHeader,
                to: emails.join(", "),
                subject,
                text,
              });
              await logIntegracao(empresaId, denunciaId, "email_critico", true, "enviado");
            }
          }
        } catch (e: unknown) {
          const msg = e instanceof Error ? e.message : String(e);
          await logIntegracao(empresaId, denunciaId, "email_critico", false, msg);
          logger.warn("email crítico falhou", { denunciaId, msg });
        }
      }
    }
  }

  if (integ.webhookAtivo === true && integ.webhookUrl && (integ.webhookEventos || []).includes("denuncia_criada")) {
    const canRun = await ensureIntegracaoJobOnce(db, `${jobBase}_webhook_criada`, {
      empresaId,
      denunciaId,
      tipo: "webhook_denuncia_criada",
    });
    if (canRun) {
      await postWebhook(integ, empresaId, denunciaId, "denuncia_criada", {
        protocolo: String(d.protocolo || ""),
        status: String(d.status || ""),
        prioridade,
      });
    }
  }
}

export async function processIntegrationsOnDenunciaAtualizada(
  denunciaId: string,
  before: Record<string, unknown> | undefined,
  after: Record<string, unknown> | undefined,
): Promise<void> {
  if (!after) return;
  const empresaId = String(after.empresaId || "").trim();
  if (!empresaId) return;
  const integSnap = await db.collection("empresa_integracoes").doc(empresaId).get();
  const integ = (integSnap.data() || {}) as EmpresaIntegracoesDoc;
  if (integ.webhookAtivo !== true || !integ.webhookUrl) return;
  if (!(integ.webhookEventos || []).includes("status_alterado")) return;
  const st0 = before ? String(before.status || "") : "";
  const st1 = String(after.status || "");
  if (st0 === st1) return;

  const jobId = `${empresaId}_${denunciaId}_webhook_status_${st1}`;
  const canRun = await ensureIntegracaoJobOnce(db, jobId, { empresaId, denunciaId, tipo: "webhook_status" });
  if (!canRun) return;

  await postWebhook(integ, empresaId, denunciaId, "status_alterado", {
    protocolo: String(after.protocolo || ""),
    statusAnterior: st0,
    statusNovo: st1,
  });
}

async function postWebhook(
  integ: EmpresaIntegracoesDoc,
  empresaId: string,
  denunciaId: string,
  evento: string,
  payload: Record<string, unknown>,
): Promise<void> {
  const url = integ.webhookUrl!.trim();
  const bodyObj = {
    evento,
    empresaId,
    denunciaId,
    ocorridoEm: new Date().toISOString(),
    dados: payload,
  };
  const raw = JSON.stringify(bodyObj);
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
    "User-Agent": "MasterPalm-CIPA-Webhook/1",
  };
  const secret = integ.webhookSecret?.trim();
  if (secret) {
    const sig = crypto.createHmac("sha256", secret).update(raw).digest("hex");
    headers["X-Cipa-Signature"] = `sha256=${sig}`;
  }
  try {
    const ac = new AbortController();
    const t = setTimeout(() => ac.abort(), 8000);
    const res = await fetch(url, { method: "POST", headers, body: raw, signal: ac.signal });
    clearTimeout(t);
    const ok = res.ok;
    await logIntegracao(
      empresaId,
      denunciaId,
      "webhook",
      ok,
      `HTTP ${res.status} ${res.statusText}`.slice(0, 500),
    );
  } catch (e: unknown) {
    const msg = e instanceof Error ? e.message : String(e);
    await logIntegracao(empresaId, denunciaId, "webhook", false, msg);
    logger.warn("webhook falhou", { denunciaId, msg });
  }
}

import * as admin from "firebase-admin";

import { validarAssinaturaWebhookMercadoPago } from "./mp_webhook_signature";
import { processarEventoWebhookPagamentoSaas } from "./saas_payment_apply";
import { logger } from "../utils/logger";

/** Request mínima (Express / Firebase HTTPS) — query alinhado ao ParsedQs do Express. */
interface WebhookReq {
  method?: string;
  query: Record<string, unknown>;
  body?: Record<string, unknown>;
  headers?: Record<string, string | string[] | undefined>;
}

interface WebhookRes {
  status: (code: number) => WebhookRes;
  send: (body: string) => void;
}

function isFunctionsEmulator(): boolean {
  return process.env.FUNCTIONS_EMULATOR === "true";
}

function extrairPaymentId(req: WebhookReq): string {
  const q = req.query;
  const b = req.body;

  const fromQueryDataId = q["data.id"];
  if (typeof fromQueryDataId === "string" && fromQueryDataId.trim()) return fromQueryDataId.trim();
  if (Array.isArray(fromQueryDataId) && fromQueryDataId[0] != null) {
    return String(fromQueryDataId[0]).trim();
  }

  const topic = typeof q["topic"] === "string" ? q["topic"] : "";
  const id = typeof q["id"] === "string" ? q["id"] : "";
  if (topic === "payment" && id.trim()) return id.trim();

  if (b && typeof b === "object") {
    const data = b.data as Record<string, unknown> | undefined;
    if (data && typeof data.id === "string" && data.id.trim()) return data.id.trim();
    if (typeof b.id === "string" && b.id.trim()) return b.id.trim();
  }

  return "";
}

function headerOne(req: WebhookReq, name: string): string {
  const h = req.headers;
  if (!h || typeof h !== "object") return "";
  const key = name.toLowerCase();
  const v = (h as Record<string, string | string[] | undefined>)[key];
  if (Array.isArray(v)) return String(v[0] ?? "").trim();
  if (typeof v === "string") return v.trim();
  return "";
}

/**
 * HTTP webhook Mercado Pago — somente cobrança SaaS MasterPalm (metadata saasEmpresaId).
 */
export function criarHandlerWebhookSaas(
  db: admin.firestore.Firestore,
  getAccessToken: () => string,
  getWebhookSecret?: () => string,
): (req: unknown, res: unknown) => Promise<void> {
  return async (req: unknown, res: unknown) => {
    const r = req as unknown as WebhookReq;
    const s = res as WebhookRes;
    if (r.method !== "POST" && r.method !== "GET") {
      s.status(405).send("Method Not Allowed");
      return;
    }

    const paymentId = extrairPaymentId(r);
    if (!paymentId) {
      s.status(200).send("ok");
      return;
    }

    try {
      const webhookSecret = getWebhookSecret?.().trim() ?? "";
      const emulator = isFunctionsEmulator();

      if (!webhookSecret && !emulator) {
        logger.error("webhook_saas_secret_ausente_producao");
        s.status(503).send("Webhook secret not configured");
        return;
      }

      if (webhookSecret) {
        const ok = validarAssinaturaWebhookMercadoPago({
          secret: webhookSecret,
          xSignatureHeader: headerOne(r, "x-signature"),
          xRequestIdHeader: headerOne(r, "x-request-id"),
          dataId: paymentId,
          maxSkewSec: 600,
          nowSec: Math.floor(Date.now() / 1000),
        });
        if (!ok) {
          logger.warn("webhook_saas_assinatura_invalida", { paymentId: paymentId.slice(0, 32) });
          s.status(403).send("Invalid signature");
          return;
        }
      }

      const token = getAccessToken();
      if (!token) {
        logger.warn("webhook_saas sem token configurado");
        s.status(503).send("Payment provider not configured");
        return;
      }

      const result = await processarEventoWebhookPagamentoSaas(db, token, paymentId);
      if (result.erro === "payment_fetch_failed") {
        s.status(500).send("Payment fetch failed");
        return;
      }
      if (result.ignorado) {
        logger.info("webhook_saas_ignorado", { paymentId, motivo: result.ignorado });
      }
      s.status(200).send("ok");
    } catch (e: unknown) {
      const msg = e instanceof Error ? e.message : String(e);
      logger.error("webhook_saas_erro", { paymentId, msg: msg.slice(0, 200) });
      s.status(500).send("error");
    }
  };
}

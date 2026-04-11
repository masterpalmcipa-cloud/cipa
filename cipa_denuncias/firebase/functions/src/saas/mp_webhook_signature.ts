import * as crypto from "crypto";

/**
 * Valida origem do webhook Mercado Pago via `x-signature` (HMAC-SHA256).
 * @see https://www.mercadopago.com.br/developers/en/docs/your-integrations/notifications/webhooks
 */
function parseXSignature(header: string): { ts: string; v1: string } | null {
  const parts = header.split(",").map((p) => p.trim());
  let ts = "";
  let v1 = "";
  for (const part of parts) {
    const eq = part.indexOf("=");
    if (eq <= 0) continue;
    const k = part.slice(0, eq).trim();
    const v = part.slice(eq + 1).trim();
    if (k === "ts") ts = v;
    else if (k === "v1") v1 = v;
  }
  if (!ts || !v1) return null;
  return { ts, v1 };
}

function normalizarDataIdParaTemplate(id: string): string {
  const t = id.trim();
  if (!t) return t;
  if (/^[a-zA-Z0-9]+$/.test(t)) return t.toLowerCase();
  return t;
}

export interface ValidarMpWebhookOpts {
  secret: string;
  xSignatureHeader: string;
  xRequestIdHeader: string;
  dataId: string;
  /** Janela máxima de diferença do `ts` (segundos). Omitir = não validar relógio. */
  maxSkewSec?: number;
  nowSec?: number;
}

/**
 * Retorna true se a assinatura confere ou se [secret] estiver vazio (modo legado).
 */
export function validarAssinaturaWebhookMercadoPago(opts: ValidarMpWebhookOpts): boolean {
  const secret = opts.secret.trim();
  if (!secret) return true;

  const sig = parseXSignature(opts.xSignatureHeader);
  if (!sig) return false;

  const dataId = normalizarDataIdParaTemplate(opts.dataId);
  if (!dataId) return false;

  const requestId = opts.xRequestIdHeader.trim();
  if (!requestId) return false;

  if (opts.maxSkewSec != null && opts.maxSkewSec > 0 && opts.nowSec != null) {
    const tsNum = Number(sig.ts);
    if (!Number.isFinite(tsNum)) return false;
    if (Math.abs(opts.nowSec - tsNum) > opts.maxSkewSec) return false;
  }

  const template = `id:${dataId};request-id:${requestId};ts:${sig.ts};`;
  const hmac = crypto.createHmac("sha256", secret).update(template).digest("hex");
  if (hmac.length !== sig.v1.length) return false;
  try {
    return crypto.timingSafeEqual(Buffer.from(hmac, "utf8"), Buffer.from(sig.v1, "utf8"));
  } catch {
    return false;
  }
}

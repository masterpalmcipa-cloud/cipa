import * as admin from "firebase-admin";
import { createHash } from "crypto";
import { HttpsError } from "firebase-functions/v2/https";

import { logger } from "../utils/logger";

export type RateLimitTipo =
  | "denuncia_publica"
  | "psico_pin"
  | "psico_ia"
  | "psico_criar_sessao"
  | "psico_msg"
  | "registrar_admin"
  | "checkout_saas"
  | "reenviar_alerta";

interface RateLimitConfig {
  max: number;
  windowMs: number;
}

const CONFIG: Record<RateLimitTipo, RateLimitConfig> = {
  denuncia_publica: { max: 8, windowMs: 60 * 60 * 1000 },
  psico_pin: { max: 12, windowMs: 15 * 60 * 1000 },
  psico_ia: { max: 40, windowMs: 60 * 60 * 1000 },
  psico_criar_sessao: { max: 6, windowMs: 60 * 60 * 1000 },
  psico_msg: { max: 120, windowMs: 60 * 60 * 1000 },
  registrar_admin: { max: 5, windowMs: 24 * 60 * 60 * 1000 },
  checkout_saas: { max: 15, windowMs: 60 * 60 * 1000 },
  reenviar_alerta: { max: 30, windowMs: 60 * 60 * 1000 },
};

export function hashRateLimitKeyPart(raw: string): string {
  const t = raw.trim();
  if (!t) return "anon";
  return createHash("sha256").update(t, "utf8").digest("hex").slice(0, 24);
}

function docId(tipo: RateLimitTipo, scopeKey: string): string {
  const scope = hashRateLimitKeyPart(scopeKey);
  return `${tipo}_${scope}`;
}

/**
 * Contador por janela deslizante (reset quando expira).
 * Coleção `rate_limits` — somente backend (rules: deny client).
 */
export async function assertRateLimit(
  db: admin.firestore.Firestore,
  tipo: RateLimitTipo,
  scopeKey: string,
): Promise<void> {
  const cfg = CONFIG[tipo];
  const ref = db.collection("rate_limits").doc(docId(tipo, scopeKey));
  const now = Date.now();

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const data = snap.data() as { count?: number; windowStartMs?: number } | undefined;
    let count = typeof data?.count === "number" ? data.count : 0;
    let windowStartMs = typeof data?.windowStartMs === "number" ? data.windowStartMs : now;

    if (now - windowStartMs > cfg.windowMs) {
      count = 0;
      windowStartMs = now;
    }

    if (count >= cfg.max) {
      logger.warn("rate_limited", { tipo, scopeHash: hashRateLimitKeyPart(scopeKey) });
      throw new HttpsError(
        "resource-exhausted",
        "Muitas tentativas em pouco tempo. Aguarde alguns minutos e tente novamente.",
      );
    }

    tx.set(
      ref,
      {
        tipo,
        count: count + 1,
        windowStartMs,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
  });
}

export function clientIpHashFromRequest(rawIp: string | undefined): string {
  return hashRateLimitKeyPart(rawIp ?? "unknown");
}

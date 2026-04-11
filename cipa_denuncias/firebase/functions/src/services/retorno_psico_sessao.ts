import { createHash, timingSafeEqual } from "crypto";
import type { Firestore } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";

function hashPin(pin: string, salt: string): string {
  return createHash("sha256").update(`${pin}${salt}`, "utf8").digest("hex");
}

function safeEqualHex(a: string, b: string): boolean {
  try {
    const ba = Buffer.from(a, "hex");
    const bb = Buffer.from(b, "hex");
    if (ba.length !== bb.length) return false;
    return timingSafeEqual(ba, bb);
  } catch {
    return false;
  }
}

export interface RetornoPsicoSessaoPayload {
  empresaSlug?: string;
  protocolo?: string;
  pin?: string;
}

export interface RetornoPsicoSessaoResult {
  ok: true;
  sessionId: string;
}

/**
 * Retorno anônimo à sessão de apoio psicológico: valida protocolo + PIN (mesmo esquema da denúncia).
 */
export async function executarRetornoPsicoSessao(
  db: Firestore,
  data: RetornoPsicoSessaoPayload,
): Promise<RetornoPsicoSessaoResult> {
  const empresaSlug = data.empresaSlug?.trim();
  const protocolo = data.protocolo?.trim();
  const pin = data.pin?.trim();
  if (!empresaSlug || !protocolo || !pin) {
    throw new HttpsError("invalid-argument", "Informe empresa, protocolo e PIN.");
  }

  const empQ = await db
    .collection("empresas")
    .where("slug", "==", empresaSlug)
    .where("ativo", "==", true)
    .limit(1)
    .get();
  if (empQ.empty) {
    throw new HttpsError(
      "not-found",
      "Protocolo ou PIN incorretos. Verifique os dados e tente novamente.",
    );
  }
  const empresaId = empQ.docs[0].id;

  const qs = await db
    .collection("psico_sessoes")
    .where("empresaId", "==", empresaId)
    .where("protocolo", "==", protocolo)
    .limit(1)
    .get();

  if (qs.empty) {
    throw new HttpsError(
      "not-found",
      "Protocolo ou PIN incorretos. Verifique os dados e tente novamente.",
    );
  }

  const snap = qs.docs[0];
  const d = snap.data() as Record<string, unknown>;
  const pinSalt = typeof d.pinSalt === "string" ? d.pinSalt.trim() : "";
  const pinHash = typeof d.pinHash === "string" ? d.pinHash.trim().toLowerCase() : "";

  if (!pinSalt || !pinHash || pinHash.length !== 64) {
    throw new HttpsError(
      "failed-precondition",
      "Esta sessão não possui retorno por PIN configurado.",
    );
  }

  const expected = hashPin(pin, pinSalt);
  if (!safeEqualHex(expected, pinHash)) {
    throw new HttpsError(
      "not-found",
      "Protocolo ou PIN incorretos. Verifique os dados e tente novamente.",
    );
  }

  return { ok: true, sessionId: snap.id };
}

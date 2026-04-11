import { createHash, timingSafeEqual } from "crypto";
import type { Firestore, Timestamp } from "firebase-admin/firestore";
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

export interface ConsultarAcompanhamentoPayload {
  protocolo?: string;
  pin?: string;
}

export interface ConsultarAcompanhamentoResult {
  ok: true;
  protocolo: string;
  status: string;
  updatedAt: string | null;
  resumoPublico: string | null;
}

/**
 * Consulta pública: valida protocolo + PIN contra pinHash/pinSalt (SHA-256).
 * Respostas genéricas para não vazar se o protocolo existe com PIN errado.
 */
export async function executarConsultarAcompanhamentoDenuncia(
  db: Firestore,
  data: ConsultarAcompanhamentoPayload,
): Promise<ConsultarAcompanhamentoResult> {
  const protocolo = data.protocolo?.trim();
  const pin = data.pin?.trim();
  if (!protocolo || !pin) {
    throw new HttpsError("invalid-argument", "Informe protocolo e PIN.");
  }

  const qs = await db.collection("denuncias").where("protocolo", "==", protocolo).limit(1).get();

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
      "Esta denúncia não possui acompanhamento por PIN configurado.",
    );
  }

  const expected = hashPin(pin, pinSalt);
  if (!safeEqualHex(expected, pinHash)) {
    throw new HttpsError(
      "not-found",
      "Protocolo ou PIN incorretos. Verifique os dados e tente novamente.",
    );
  }

  const status = typeof d.status === "string" ? d.status : "recebida";
  const resumo =
    typeof d.resumoPublico === "string" && d.resumoPublico.trim().length > 0
      ? (d.resumoPublico as string).trim()
      : null;

  let updatedAtIso: string | null = null;
  const u = d.updatedAt;
  if (u != null && typeof (u as Timestamp).toDate === "function") {
    updatedAtIso = (u as Timestamp).toDate().toISOString();
  }

  return {
    ok: true,
    protocolo,
    status,
    updatedAt: updatedAtIso,
    resumoPublico: resumo,
  };
}

import { createHash, randomBytes, timingSafeEqual } from "crypto";
import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";

const MAX_TENTATIVAS_PIN = 8;
const BLOQUEIO_MS = 15 * 60 * 1000;
const ACCESS_TOKEN_TTL_MS = 48 * 60 * 60 * 1000;

export function gerarPinNumerico6(): string {
  const n = randomBytes(4).readUInt32BE(0) % 1_000_000;
  return n.toString().padStart(6, "0");
}

export function gerarPinSaltHex(): string {
  return randomBytes(32).toString("hex");
}

export function hashPin(pin: string, salt: string): string {
  return createHash("sha256").update(`${pin}${salt}`, "utf8").digest("hex");
}

export function safeEqualHex(a: string, b: string): boolean {
  try {
    const ba = Buffer.from(a, "hex");
    const bb = Buffer.from(b, "hex");
    if (ba.length !== bb.length) return false;
    return timingSafeEqual(ba, bb);
  } catch {
    return false;
  }
}

export function gerarAccessTokenVisitante(): string {
  return randomBytes(32).toString("hex");
}

export function hashAccessToken(token: string): string {
  return createHash("sha256").update(token.trim(), "utf8").digest("hex");
}

export interface PsicoPinFields {
  pinTentativasInvalidas?: number;
  pinBloqueadoAte?: admin.firestore.Timestamp | null;
}

export function assertPinNaoBloqueado(data: PsicoPinFields): void {
  const ate = data.pinBloqueadoAte;
  if (ate && ate.toMillis() > Date.now()) {
    throw new HttpsError(
      "resource-exhausted",
      "Muitas tentativas incorretas. Aguarde alguns minutos antes de tentar de novo.",
    );
  }
}

export async function registrarPinInvalido(
  ref: admin.firestore.DocumentReference,
  data: PsicoPinFields,
): Promise<void> {
  const prev = typeof data.pinTentativasInvalidas === "number" ? data.pinTentativasInvalidas : 0;
  const next = prev + 1;
  const patch: Record<string, unknown> = {
    pinTentativasInvalidas: next,
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };
  if (next >= MAX_TENTATIVAS_PIN) {
    patch.pinBloqueadoAte = admin.firestore.Timestamp.fromMillis(Date.now() + BLOQUEIO_MS);
  }
  await ref.update(patch);
}

export async function limparPinTentativasERegistrarAcesso(
  ref: admin.firestore.DocumentReference,
  accessToken: string,
): Promise<void> {
  const expira = admin.firestore.Timestamp.fromMillis(Date.now() + ACCESS_TOKEN_TTL_MS);
  await ref.update({
    pinTentativasInvalidas: 0,
    pinBloqueadoAte: admin.firestore.FieldValue.delete(),
    visitanteAccessTokenHash: hashAccessToken(accessToken),
    visitanteAccessExpiraEm: expira,
    ultimoAcessoEm: admin.firestore.FieldValue.serverTimestamp(),
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  });
}

export function validarAccessTokenVisitante(
  data: Record<string, unknown>,
  accessToken: string,
): boolean {
  const hash = typeof data.visitanteAccessTokenHash === "string" ? data.visitanteAccessTokenHash : "";
  const exp = data.visitanteAccessExpiraEm as admin.firestore.Timestamp | undefined;
  if (!hash || !accessToken.trim()) return false;
  if (exp && exp.toMillis() < Date.now()) return false;
  return safeEqualHex(hashAccessToken(accessToken), hash);
}

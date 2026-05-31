import type { Firestore } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";

import { assertRateLimit, clientIpHashFromRequest } from "../security/rate_limit";
import {
  assertPinNaoBloqueado,
  gerarAccessTokenVisitante,
  hashPin,
  limparPinTentativasERegistrarAcesso,
  registrarPinInvalido,
  safeEqualHex,
} from "./psico_pin_security";

export interface RetornoPsicoSessaoPayload {
  empresaSlug?: string;
  protocolo?: string;
  pin?: string;
}

export interface RetornoPsicoSessaoResult {
  ok: true;
  sessionId: string;
  accessToken: string;
}

/**
 * Retorno anônimo à sessão de apoio psicológico: valida protocolo + PIN no servidor.
 */
export async function executarRetornoPsicoSessao(
  db: Firestore,
  data: RetornoPsicoSessaoPayload,
  clientIp?: string,
): Promise<RetornoPsicoSessaoResult> {
  const empresaSlug = data.empresaSlug?.trim();
  const protocolo = data.protocolo?.trim();
  const pin = data.pin?.trim();
  if (!empresaSlug || !protocolo || !pin) {
    throw new HttpsError("invalid-argument", "Informe empresa, protocolo e PIN.");
  }

  const ipHash = clientIpHashFromRequest(clientIp);
  await assertRateLimit(db, "psico_pin", `${empresaSlug}_${protocolo}_${ipHash}`);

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
  const ref = snap.ref;
  const d = snap.data() as Record<string, unknown>;
  assertPinNaoBloqueado(d);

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
    await registrarPinInvalido(ref, d);
    throw new HttpsError(
      "not-found",
      "Protocolo ou PIN incorretos. Verifique os dados e tente novamente.",
    );
  }

  const accessToken = gerarAccessTokenVisitante();
  await limparPinTentativasERegistrarAcesso(ref, accessToken);

  return { ok: true, sessionId: snap.id, accessToken };
}

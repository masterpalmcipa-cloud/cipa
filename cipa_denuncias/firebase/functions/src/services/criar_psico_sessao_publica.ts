import { randomBytes } from "crypto";
import type { Firestore } from "firebase-admin/firestore";
import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";

import { assertRateLimit, clientIpHashFromRequest } from "../security/rate_limit";
import {
  gerarAccessTokenVisitante,
  gerarPinNumerico6,
  gerarPinSaltHex,
  hashAccessToken,
  hashPin,
} from "./psico_pin_security";

export interface CriarPsicoSessaoPublicaPayload {
  empresaSlug?: string;
  denunciaId?: string;
}

export interface CriarPsicoSessaoPublicaResult {
  ok: true;
  sessionId: string;
  protocolo: string;
  pinAcompanhamento: string;
  accessToken: string;
}

function gerarProtocoloPsico(): string {
  const ts = Date.now().toString(36).toUpperCase();
  const rnd = randomBytes(3).toString("hex").toUpperCase();
  return `PS-${ts}-${rnd}`.slice(0, 80);
}

export async function executarCriarPsicoSessaoPublica(
  db: Firestore,
  data: CriarPsicoSessaoPublicaPayload,
  clientIp?: string,
): Promise<CriarPsicoSessaoPublicaResult> {
  const empresaSlug = data.empresaSlug?.trim();
  if (!empresaSlug) {
    throw new HttpsError("invalid-argument", "Informe o canal da empresa.");
  }

  const empQ = await db
    .collection("empresas")
    .where("slug", "==", empresaSlug)
    .where("ativo", "==", true)
    .limit(1)
    .get();
  if (empQ.empty) {
    throw new HttpsError("not-found", "Canal indisponível.");
  }
  const empresaId = empQ.docs[0].id;

  const ipHash = clientIpHashFromRequest(clientIp);
  await assertRateLimit(db, "psico_criar_sessao", `${empresaId}_${ipHash}`);

  const protocolo = gerarProtocoloPsico();
  const pinAcompanhamento = gerarPinNumerico6();
  const pinSalt = gerarPinSaltHex();
  const pinHash = hashPin(pinAcompanhamento, pinSalt);
  const accessToken = gerarAccessTokenVisitante();

  const denId = data.denunciaId?.trim();
  const doc: Record<string, unknown> = {
    empresaId,
    empresaSlug,
    status: "aberta",
    protocolo,
    pinSalt,
    pinHash,
    visitanteAccessTokenHash: hashAccessToken(accessToken),
    visitanteAccessExpiraEm: admin.firestore.Timestamp.fromMillis(Date.now() + 48 * 60 * 60 * 1000),
    pinTentativasInvalidas: 0,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };
  if (denId) doc.denunciaId = denId;

  const ref = await db.collection("psico_sessoes").add(doc);

  return {
    ok: true,
    sessionId: ref.id,
    protocolo,
    pinAcompanhamento,
    accessToken,
  };
}

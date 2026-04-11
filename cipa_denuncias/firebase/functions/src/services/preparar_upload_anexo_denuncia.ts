import * as admin from "firebase-admin";
import type { Firestore } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";

import { logger } from "../utils/logger";
import {
  MAX_ANEXO_BYTES,
  imagemUrlVazia,
  resolveExtAndContentType,
} from "./upload_anexo_common";

export { MAX_ANEXO_BYTES } from "./upload_anexo_common";

/** TTL da URL assinada (PUT). Curto o suficiente para reduzir janela de abuso. */
const URL_TTL_MS = 10 * 60 * 1000;

export interface PrepararUploadAnexoPayload {
  denunciaId?: string;
  /** Extensão informada pelo cliente; o path e o content-type são derivados após validação (ex.: jpeg → jpg + image/jpeg). */
  fileExtension?: string;
}

export interface PrepararUploadAnexoResult {
  ok: true;
  uploadMethod: "PUT";
  uploadUrl: string;
  storagePath: string;
  contentType: string;
  /** Headers que o cliente deve enviar no PUT (obrigatório para assinatura v4 coerente). */
  requiredHeaders: Record<string, string>;
  expiresAtMs: number;
  maxBytes: number;
}

/**
 * Valida a denúncia no Firestore e gera URL v4 assinada para PUT no path oficial do projeto.
 * Não exige autenticação (fluxo público após create); confiança vem do documento existente + imagemUrl vazia.
 */
export async function executarPrepararUploadAnexoDenuncia(
  db: Firestore,
  data: PrepararUploadAnexoPayload,
): Promise<PrepararUploadAnexoResult> {
  const denunciaId = data.denunciaId?.trim();
  if (!denunciaId) {
    throw new HttpsError("invalid-argument", "denunciaId é obrigatório.");
  }

  const extRaw = data.fileExtension?.trim();
  if (!extRaw) {
    throw new HttpsError("invalid-argument", "fileExtension é obrigatório.");
  }

  const { pathExt, contentType } = resolveExtAndContentType(extRaw);

  const snap = await db.collection("denuncias").doc(denunciaId).get();
  if (!snap.exists) {
    throw new HttpsError("not-found", "Denúncia não encontrada.");
  }

  const doc = snap.data() as Record<string, unknown>;
  if (!imagemUrlVazia(doc)) {
    throw new HttpsError(
      "failed-precondition",
      "Esta denúncia já possui anexo registrado.",
    );
  }

  const empresaId = (doc.empresaId as string | undefined)?.trim();
  if (!empresaId) {
    throw new HttpsError("failed-precondition", "Denúncia sem empresaId.");
  }

  const storagePath = `denuncias/${empresaId}/${denunciaId}.${pathExt}`;
  const bucket = admin.storage().bucket();
  const file = bucket.file(storagePath);

  const expires = Date.now() + URL_TTL_MS;

  const [uploadUrl] = await file.getSignedUrl({
    version: "v4",
    action: "write",
    expires,
    contentType,
  });

  logger.info("prepararUploadAnexoDenuncia: signed URL emitida", {
    denunciaId,
    storagePath,
  });

  return {
    ok: true,
    uploadMethod: "PUT",
    uploadUrl,
    storagePath,
    contentType,
    requiredHeaders: {
      "Content-Type": contentType,
    },
    expiresAtMs: expires,
    maxBytes: MAX_ANEXO_BYTES,
  };
}

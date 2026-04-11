import { randomUUID } from "crypto";
import * as admin from "firebase-admin";
import type { Firestore } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";

import { logger } from "../utils/logger";
import {
  MAX_ANEXO_BYTES,
  imagemUrlVazia,
  resolveExtAndContentType,
} from "./upload_anexo_common";

const ALLOWED_CONTENT_TYPES = new Set(["image/jpeg", "image/png", "image/webp"]);

export interface ConfirmarUploadAnexoPayload {
  denunciaId?: string;
  fileExtension?: string;
}

export interface ConfirmarUploadAnexoResult {
  ok: true;
  imagemUrl: string;
  storagePath: string;
}

function buildFirebaseDownloadUrl(bucketName: string, storagePath: string, token: string): string {
  const encodedPath = encodeURIComponent(storagePath);
  return `https://firebasestorage.googleapis.com/v0/b/${bucketName}/o/${encodedPath}?alt=media&token=${token}`;
}

/**
 * Após PUT na signed URL: valida objeto no Storage, tamanho/MIME e devolve URL de download
 * no formato esperado pelo app e pelas regras do Firestore (`urlDownloadFirebaseStorage`).
 */
export async function executarConfirmarUploadAnexoDenuncia(
  db: Firestore,
  data: ConfirmarUploadAnexoPayload,
): Promise<ConfirmarUploadAnexoResult> {
  const denunciaId = data.denunciaId?.trim();
  if (!denunciaId) {
    throw new HttpsError("invalid-argument", "denunciaId é obrigatório.");
  }

  const extRaw = data.fileExtension?.trim();
  if (!extRaw) {
    throw new HttpsError("invalid-argument", "fileExtension é obrigatório.");
  }

  const { pathExt, contentType: expectedCt } = resolveExtAndContentType(extRaw);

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

  const [exists] = await file.exists();
  if (!exists) {
    throw new HttpsError(
      "failed-precondition",
      "Arquivo não encontrado. Conclua o envio da imagem antes de confirmar.",
    );
  }

  const [gcsMeta] = await file.getMetadata();
  const sizeNum = Number(gcsMeta.size ?? 0);
  if (!Number.isFinite(sizeNum) || sizeNum <= 0) {
    throw new HttpsError(
      "failed-precondition",
      "Não foi possível validar o tamanho do arquivo.",
    );
  }
  if (sizeNum > MAX_ANEXO_BYTES) {
    await file.delete().catch(() => {
      /* best effort */
    });
    throw new HttpsError(
      "failed-precondition",
      "Arquivo excede o tamanho máximo permitido (5 MB).",
    );
  }

  const actualCt = (gcsMeta.contentType || "").trim().toLowerCase();
  if (!ALLOWED_CONTENT_TYPES.has(actualCt)) {
    throw new HttpsError("failed-precondition", "Tipo de arquivo não permitido.");
  }
  if (actualCt !== expectedCt.toLowerCase()) {
    throw new HttpsError(
      "failed-precondition",
      "Tipo do arquivo não corresponde ao formato declarado.",
    );
  }

  const customMeta = gcsMeta.metadata ?? {};
  let token =
    typeof customMeta.firebaseStorageDownloadTokens === "string"
      ? customMeta.firebaseStorageDownloadTokens.split(",")[0]!.trim()
      : "";

  if (!token) {
    token = randomUUID();
    await file.setMetadata({
      metadata: {
        ...customMeta,
        firebaseStorageDownloadTokens: token,
      },
    });
  }

  const bucketName = bucket.name;
  const imagemUrl = buildFirebaseDownloadUrl(bucketName, storagePath, token);

  const ref = db.collection("denuncias").doc(denunciaId);
  try {
    await db.runTransaction(async (tx) => {
      const fresh = await tx.get(ref);
      if (!fresh.exists) {
        throw new HttpsError("not-found", "Denúncia não encontrada.");
      }
      const d = fresh.data() as Record<string, unknown>;
      if (!imagemUrlVazia(d)) {
        throw new HttpsError(
          "failed-precondition",
          "Esta denúncia já possui anexo registrado.",
        );
      }
      tx.update(ref, {
        imagemUrl,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    });
  } catch (e: unknown) {
    if (e instanceof HttpsError) throw e;
    const msg = e instanceof Error ? e.message : String(e);
    logger.error("confirmarUploadAnexoDenuncia: falha ao gravar imagemUrl no Firestore", {
      denunciaId,
      msg,
    });
    throw new HttpsError(
      "internal",
      `Não foi possível registrar a URL do anexo: ${msg}`.slice(0, 500),
    );
  }

  logger.info("confirmarUploadAnexoDenuncia: concluído", { denunciaId, storagePath });

  return {
    ok: true,
    imagemUrl,
    storagePath,
  };
}

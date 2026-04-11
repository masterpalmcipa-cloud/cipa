import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";

import { logger } from "../utils/logger";

const MASTERPALM_DONO_EMAIL = "masterpalm26@gmail.com";

export interface SalvarWhatsappCloudApiPayload {
  empresaId?: string;
  accessToken?: string;
  phoneNumberId?: string;
  apiVersion?: string;
  /** Se true, remove credenciais da empresa (volta a depender só do fallback da plataforma, se existir). */
  remover?: boolean;
}

function podeEditarCadastroWhatsapp(role: string, email: string | undefined): boolean {
  const em = (email ?? "").trim().toLowerCase();
  if (em === MASTERPALM_DONO_EMAIL) return true;
  return role === "admin" || role === "dono";
}

export async function executarSalvarWhatsappCloudApi(
  db: admin.firestore.Firestore,
  uid: string,
  data: SalvarWhatsappCloudApiPayload,
): Promise<{ ok: boolean; configurado: boolean }> {
  const empresaId = data.empresaId?.trim();
  if (!empresaId) {
    throw new HttpsError("invalid-argument", "empresaId é obrigatório.");
  }

  const adminSnap = await db.collection("usuarios_admin").doc(uid).get();
  if (!adminSnap.exists) {
    throw new HttpsError("permission-denied", "Usuário sem cadastro administrativo.");
  }
  const adm = adminSnap.data() as {
    ativo?: boolean;
    empresaId?: string;
    empresaIds?: string[];
    role?: string;
    email?: string;
  };
  if (adm.ativo !== true) {
    throw new HttpsError("permission-denied", "Usuário inativo.");
  }
  if (!podeEditarCadastroWhatsapp(String(adm.role ?? ""), adm.email)) {
    throw new HttpsError("permission-denied", "Sem permissão para alterar integração WhatsApp.");
  }

  const eid = typeof adm.empresaId === "string" ? adm.empresaId.trim() : "";
  const allowed =
    (eid !== "" && eid === empresaId) ||
    (eid === "" && Array.isArray(adm.empresaIds) && adm.empresaIds.includes(empresaId));
  if (!allowed) {
    throw new HttpsError("permission-denied", "Sem permissão para esta empresa.");
  }

  const refConfig = db
    .collection("empresas")
    .doc(empresaId)
    .collection("integracao_whatsapp")
    .doc("config");

  const refEmpresa = db.collection("empresas").doc(empresaId);

  if (data.remover === true) {
    await refConfig.delete();
    await refEmpresa.set(
      {
        whatsappCloudApiConfigurado: false,
        whatsappCloudApiAtualizadoEm: admin.firestore.FieldValue.delete(),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    logger.info("WhatsApp Cloud API: credenciais removidas", { empresaId });
    return { ok: true, configurado: false };
  }

  const accessToken = String(data.accessToken ?? "").trim();
  const phoneNumberId = String(data.phoneNumberId ?? "").trim();
  const apiVersion = String(data.apiVersion ?? "").trim() || "v21.0";

  if (!accessToken || !phoneNumberId) {
    throw new HttpsError("invalid-argument", "accessToken e phoneNumberId são obrigatórios.");
  }

  await refConfig.set(
    {
      accessToken,
      phoneNumberId,
      apiVersion,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    },
    { merge: true },
  );

  await refEmpresa.set(
    {
      whatsappCloudApiConfigurado: true,
      whatsappCloudApiAtualizadoEm: admin.firestore.FieldValue.serverTimestamp(),
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    },
    { merge: true },
  );

  logger.info("WhatsApp Cloud API: credenciais salvas (empresa)", { empresaId });
  return { ok: true, configurado: true };
}

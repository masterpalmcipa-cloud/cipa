import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";

import { criarEmpresaPadraoNovoAdmin } from "./empresa_registro_padrao";
import { buildSaasBillingForNewEmpresa } from "../saas/saas_billing_mirror";
import type { SaasPlanoContrato } from "../saas/saas_constants";
import { logger } from "../utils/logger";

/** Mesmo e-mail autorizado nas firestore.rules para `isDonoMasterPalm`. */
const EMAIL_DONO = "masterpalm26@gmail.com";

const PLANOS_VALIDOS = new Set(["free", "mensal", "trimestral", "anual"]);
const DIAS_TRIAL_GRATIS = 7;

export interface CriarUsuarioAdminPeloDonoPayload {
  email?: string;
  password?: string;
  nome?: string;
  /** `free` | `mensal` | `trimestral` | `anual` */
  planoContrato?: string;
  /** Documento em `empresas/{empresaId}`. Se vazio, cria empresa automática (igual ao cadastro público). */
  empresaId?: string;
}

/**
 * Dono MasterPalm cria conta Auth + `usuarios_admin` (sem usar o fluxo de signup no app).
 */
export async function executarCriarUsuarioAdminPeloDono(
  db: admin.firestore.Firestore,
  auth: admin.auth.Auth,
  callerEmail: string | undefined,
  data: CriarUsuarioAdminPeloDonoPayload,
): Promise<{ ok: boolean; uid: string }> {
  const em = (callerEmail ?? "").trim().toLowerCase();
  if (em !== EMAIL_DONO) {
    throw new HttpsError("permission-denied", "Apenas o dono MasterPalm pode criar usuários por aqui.");
  }

  const email = typeof data.email === "string" ? data.email.trim().toLowerCase() : "";
  const password = typeof data.password === "string" ? data.password : "";
  const nome = typeof data.nome === "string" ? data.nome.trim() : "";
  const planoRaw =
    typeof data.planoContrato === "string" ? data.planoContrato.trim().toLowerCase() : "";
  const empresaIdInput = typeof data.empresaId === "string" ? data.empresaId.trim() : "";
  let empresaId = empresaIdInput;

  if (!email || !email.includes("@")) {
    throw new HttpsError("invalid-argument", "Informe um e-mail válido.");
  }
  if (password.length < 8) {
    throw new HttpsError("invalid-argument", "A senha deve ter pelo menos 8 caracteres.");
  }
  if (!nome || nome.length > 120) {
    throw new HttpsError("invalid-argument", "Informe um nome válido (até 120 caracteres).");
  }
  if (!planoRaw || !PLANOS_VALIDOS.has(planoRaw)) {
    throw new HttpsError("invalid-argument", "Selecione um plano de contrato válido.");
  }

  let empresaNova = false;
  if (!empresaId) {
    empresaId = await criarEmpresaPadraoNovoAdmin(db, nome);
    empresaNova = true;
  } else {
    const empSnap = await db.collection("empresas").doc(empresaId).get();
    if (!empSnap.exists) {
      throw new HttpsError("failed-precondition", "Empresa não encontrada. Confira o ID em empresas/.");
    }
  }

  let uid = "";
  try {
    const created = await auth.createUser({
      email,
      password,
      displayName: nome,
    });
    uid = created.uid;
  } catch (e: unknown) {
    const err = e as { code?: string; message?: string };
    if (err.code === "auth/email-already-exists") {
      throw new HttpsError("already-exists", "Este e-mail já está cadastrado no Authentication.");
    }
    logger.error("criarUsuarioAdminPeloDono: createUser", { e });
    throw new HttpsError("internal", "Não foi possível criar o usuário. Tente outro e-mail.");
  }

  const existing = await db.collection("usuarios_admin").doc(uid).get();
  if (existing.exists) {
    try {
      await auth.deleteUser(uid);
    } catch {
      /* ignore */
    }
    throw new HttpsError("already-exists", "Já existe perfil admin para este usuário.");
  }

  const now = admin.firestore.Timestamp.now();
  const doc: Record<string, unknown> = {
    nome,
    email,
    empresaId,
    planoContrato: planoRaw,
    role: "admin",
    ativo: true,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };

  if (planoRaw === "free") {
    const trialFim = admin.firestore.Timestamp.fromMillis(
      now.toMillis() + DIAS_TRIAL_GRATIS * 24 * 60 * 60 * 1000,
    );
    doc.assinaturaStatus = "em_trial";
    doc.trialInicio = now;
    doc.trialFim = trialFim;
  } else {
    doc.assinaturaStatus = "pendente";
  }

  try {
    await db.collection("usuarios_admin").doc(uid).set(doc);
  } catch (e: unknown) {
    logger.error("criarUsuarioAdminPeloDono: firestore set", { uid, e });
    try {
      await auth.deleteUser(uid);
    } catch {
      /* ignore */
    }
    throw new HttpsError("internal", "Usuário criado no Auth mas falhou ao salvar o perfil. Tente de novo.");
  }

  if (empresaNova) {
    try {
      await db
        .collection("empresas")
        .doc(empresaId)
        .update({
          saasBilling: buildSaasBillingForNewEmpresa(uid, planoRaw as SaasPlanoContrato, now),
        });
    } catch (e: unknown) {
      logger.warn("criarUsuarioAdminPeloDono: saasBilling empresa", { empresaId, e });
    }
  }

  return { ok: true, uid };
}

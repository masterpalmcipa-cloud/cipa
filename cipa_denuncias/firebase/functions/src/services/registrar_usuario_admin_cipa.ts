import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";

import { criarEmpresaPadraoNovoAdmin } from "./empresa_registro_padrao";
import {
  buildSaasBillingForNewEmpresa,
  buildSaasBillingOnboardingPendente,
} from "../saas/saas_billing_mirror";
import type { SaasPlanoContrato } from "../saas/saas_constants";
import { logger } from "../utils/logger";

export interface RegistrarUsuarioAdminPayload {
  nome?: string;
  /** Omitido ou vazio: cadastro sem plano — escolha no primeiro login. */
  planoContrato?: string;
}

const PLANOS_VALIDOS = new Set(["free", "mensal", "trimestral", "anual"]);
const DIAS_TRIAL_GRATIS = 7;

/**
 * Cria `empresas/{auto}` + `usuarios_admin/{uid}` após signup no Auth.
 * Sem plano: `pendente_escolha` até a tela inicial de planos. Com plano: fluxo antigo.
 */
export async function executarRegistrarUsuarioAdminCipa(
  db: admin.firestore.Firestore,
  uid: string,
  data: RegistrarUsuarioAdminPayload,
): Promise<{ ok: boolean; empresaId: string }> {
  const nome = typeof data.nome === "string" ? data.nome.trim() : "";
  const planoRaw = typeof data.planoContrato === "string" ? data.planoContrato.trim().toLowerCase() : "";

  if (!nome || nome.length > 120) {
    throw new HttpsError("invalid-argument", "Informe um nome válido (até 120 caracteres).");
  }

  const semPlanoAinda = !planoRaw;
  if (!semPlanoAinda && !PLANOS_VALIDOS.has(planoRaw)) {
    throw new HttpsError("invalid-argument", "Plano de contrato inválido.");
  }

  const existing = await db.collection("usuarios_admin").doc(uid).get();
  if (existing.exists) {
    throw new HttpsError("already-exists", "Este usuário já possui cadastro no painel.");
  }

  let email = "";
  try {
    const userRecord = await admin.auth().getUser(uid);
    email = userRecord.email ?? "";
  } catch (e: unknown) {
    logger.error("registrarUsuarioAdminCipa: getUser falhou", { uid, e });
    throw new HttpsError("internal", "Não foi possível obter o e-mail do usuário.");
  }

  const empresaId = await criarEmpresaPadraoNovoAdmin(db, nome);

  const now = admin.firestore.Timestamp.now();
  const doc: Record<string, unknown> = {
    nome,
    email,
    empresaId,
    role: "admin",
    ativo: true,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };

  if (semPlanoAinda) {
    doc.planoContrato = "pendente_escolha";
    doc.assinaturaStatus = "pendente_escolha";
  } else if (planoRaw === "free") {
    doc.planoContrato = "free";
    const trialFim = admin.firestore.Timestamp.fromMillis(
      now.toMillis() + DIAS_TRIAL_GRATIS * 24 * 60 * 60 * 1000,
    );
    doc.assinaturaStatus = "em_trial";
    doc.trialInicio = now;
    doc.trialFim = trialFim;
  } else {
    doc.planoContrato = planoRaw;
    doc.assinaturaStatus = "pendente";
  }

  await db.collection("usuarios_admin").doc(uid).set(doc);

  try {
    const billing = semPlanoAinda
      ? buildSaasBillingOnboardingPendente(uid, now)
      : buildSaasBillingForNewEmpresa(uid, planoRaw as SaasPlanoContrato, now);
    await db.collection("empresas").doc(empresaId).update({
      saasBilling: billing,
    });
  } catch (e: unknown) {
    logger.warn("registrarUsuarioAdminCipa: saasBilling empresa", { empresaId, e });
  }

  return { ok: true, empresaId };
}

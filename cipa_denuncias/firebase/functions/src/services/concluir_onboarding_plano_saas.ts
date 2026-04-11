import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";

import { buildSaasBillingForNewEmpresa } from "../saas/saas_billing_mirror";
import type { SaasPlanoContrato } from "../saas/saas_constants";
import { SAAS_DIAS_TRIAL } from "../saas/saas_constants";
import { logger } from "../utils/logger";

export interface ConcluirOnboardingPlanoPayload {
  escolha?: string;
}

const PLANOS = new Set(["free", "mensal", "trimestral", "anual"]);

function adminEmpresaId(data: admin.firestore.DocumentData | undefined): string {
  if (!data) return "";
  const s = data.empresaId;
  if (typeof s === "string" && s.trim()) return s.trim();
  const leg = data.empresaIds;
  if (Array.isArray(leg) && leg.length > 0) return String(leg[0]).trim();
  return "";
}

/**
 * Primeiro acesso: usuário escolhe plano após cadastro (sem plano na tela de registro).
 */
export async function executarConcluirOnboardingPlanoSaas(
  db: admin.firestore.Firestore,
  uid: string,
  data: ConcluirOnboardingPlanoPayload,
): Promise<{ ok: boolean; precisaCheckout: boolean; tipoCheckout?: SaasPlanoContrato }> {
  const escolha = typeof data.escolha === "string" ? data.escolha.trim().toLowerCase() : "";
  if (!escolha || !PLANOS.has(escolha)) {
    throw new HttpsError("invalid-argument", "Escolha um plano válido.");
  }

  const admRef = db.collection("usuarios_admin").doc(uid);
  const admSnap = await admRef.get();
  if (!admSnap.exists) {
    throw new HttpsError("not-found", "Perfil administrativo não encontrado.");
  }
  const adm = admSnap.data()!;
  const empresaId = adminEmpresaId(adm);
  if (!empresaId) {
    throw new HttpsError("failed-precondition", "Usuário sem empresa.");
  }

  const empRef = db.collection("empresas").doc(empresaId);
  const empSnap = await empRef.get();
  if (!empSnap.exists) {
    throw new HttpsError("not-found", "Empresa não encontrada.");
  }

  const billing = (empSnap.data()?.saasBilling ?? {}) as Record<string, unknown>;
  const onboarding = billing.onboardingPlanoPendente === true;
  const status = String(billing.assinaturaStatus ?? "").trim().toLowerCase();
  const legacyPendente = status === "pendente_escolha" || String(adm.assinaturaStatus ?? "").trim() === "pendente_escolha";

  if (!onboarding && !legacyPendente) {
    throw new HttpsError("failed-precondition", "A escolha de plano inicial já foi concluída.");
  }

  const plano = escolha as SaasPlanoContrato;
  const now = admin.firestore.Timestamp.now();

  if (plano === "free") {
    const trialFim = admin.firestore.Timestamp.fromMillis(
      now.toMillis() + SAAS_DIAS_TRIAL * 24 * 60 * 60 * 1000,
    );
    const saas = {
      ...buildSaasBillingForNewEmpresa(uid, "free", now),
      onboardingPlanoPendente: false,
    };
    await empRef.update({
      saasBilling: saas,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    await admRef.update({
      planoContrato: "free",
      assinaturaStatus: "em_trial",
      trialInicio: now,
      trialFim,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    logger.info("onboarding_plano_free", { empresaId, uid });
    return { ok: true, precisaCheckout: false };
  }

  const saasPaid = {
    ...buildSaasBillingForNewEmpresa(uid, plano, now),
    onboardingPlanoPendente: false,
  };
  await empRef.update({
    saasBilling: saasPaid,
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  });
  await admRef.update({
    planoContrato: plano,
    assinaturaStatus: "pendente",
    trialInicio: null,
    trialFim: null,
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  });
  logger.info("onboarding_plano_pago_pendente_mp", { empresaId, uid, plano });
  return { ok: true, precisaCheckout: true, tipoCheckout: plano };
}

import * as admin from "firebase-admin";

import type { SaasAssinaturaStatus, SaasPlanoContrato } from "./saas_constants";
import { SAAS_DIAS_TRIAL } from "./saas_constants";

export interface SaasBillingMap {
  planoContrato: SaasPlanoContrato;
  assinaturaStatus: SaasAssinaturaStatus;
  trialInicio: admin.firestore.Timestamp | null;
  trialFim: admin.firestore.Timestamp | null;
  assinaturaExpiraEm: admin.firestore.Timestamp | null;
  filiaisSlotsPagos: number;
  ownerUserId: string;
  updatedAt: admin.firestore.FieldValue;
}

/** Cadastro sem escolha de plano — primeiro login abre tela de planos. */
export function buildSaasBillingOnboardingPendente(
  ownerUserId: string,
  now: admin.firestore.Timestamp,
): Record<string, unknown> {
  return {
    planoContrato: "pendente_escolha",
    assinaturaStatus: "pendente_escolha",
    onboardingPlanoPendente: true,
    renovacaoCancelada: false,
    trialInicio: null,
    trialFim: null,
    assinaturaExpiraEm: null,
    filiaisSlotsPagos: 0,
    ownerUserId,
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };
}

export function buildSaasBillingForNewEmpresa(
  ownerUserId: string,
  plano: SaasPlanoContrato,
  now: admin.firestore.Timestamp,
): Record<string, unknown> {
  const base: Record<string, unknown> = {
    planoContrato: plano,
    onboardingPlanoPendente: false,
    filiaisSlotsPagos: 0,
    ownerUserId,
    assinaturaExpiraEm: null,
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };

  if (plano === "free") {
    const trialFim = admin.firestore.Timestamp.fromMillis(
      now.toMillis() + SAAS_DIAS_TRIAL * 24 * 60 * 60 * 1000,
    );
    return {
      ...base,
      assinaturaStatus: "em_trial",
      trialInicio: now,
      trialFim,
    };
  }

  return {
    ...base,
    assinaturaStatus: "pendente",
    trialInicio: null,
    trialFim: null,
  };
}

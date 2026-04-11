import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";

import { logger } from "../utils/logger";

function adminEmpresaId(data: admin.firestore.DocumentData | undefined): string {
  if (!data) return "";
  const s = data.empresaId;
  if (typeof s === "string" && s.trim()) return s.trim();
  const leg = data.empresaIds;
  if (Array.isArray(leg) && leg.length > 0) return String(leg[0]).trim();
  return "";
}

function podeGerenciarSaas(data: admin.firestore.DocumentData | undefined): boolean {
  if (!data || data.ativo !== true) return false;
  const role = typeof data.role === "string" ? data.role : "leitor";
  return role === "admin" || role === "dono";
}

/**
 * Cancela renovação futura: o acesso permanece até [assinaturaExpiraEm]; após isso o tenant precisa assinar de novo.
 * Não há cobrança recorrente automática no modelo atual (Checkout Pro por período); o flag evita confusão e auditoria.
 */
export async function executarCancelarRenovacaoSaas(
  db: admin.firestore.Firestore,
  uid: string,
): Promise<{ ok: boolean }> {
  const admSnap = await db.collection("usuarios_admin").doc(uid).get();
  if (!admSnap.exists) {
    throw new HttpsError("permission-denied", "Sem cadastro administrativo.");
  }
  const adm = admSnap.data()!;
  if (!podeGerenciarSaas(adm)) {
    throw new HttpsError("permission-denied", "Apenas administradores podem gerenciar a assinatura.");
  }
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
  const status = String(billing.assinaturaStatus ?? "").trim().toLowerCase();
  if (status !== "ativa" && status !== "em_trial") {
    throw new HttpsError(
      "failed-precondition",
      "Só é possível cancelar renovação quando há assinatura ativa ou período de teste em andamento.",
    );
  }

  await empRef.update({
    "saasBilling.renovacaoCancelada": true,
    "saasBilling.renovacaoCanceladaEm": admin.firestore.FieldValue.serverTimestamp(),
    "saasBilling.updatedAt": admin.firestore.FieldValue.serverTimestamp(),
  });

  logger.info("saas_renovacao_cancelada", { empresaId, uid });
  return { ok: true };
}

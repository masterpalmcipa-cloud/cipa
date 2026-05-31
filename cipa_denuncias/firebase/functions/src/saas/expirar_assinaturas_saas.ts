import * as admin from "firebase-admin";
import type { Firestore } from "firebase-admin/firestore";

import { syncSaasBillingEmpresaEAdmins } from "./saas_billing_sync";
import { logger } from "../utils/logger";

/**
 * Marca assinaturas Pro com vigência expirada como `vencida` (empresa + admins do tenant).
 */
export async function executarExpirarAssinaturasSaas(db: Firestore): Promise<{ expiradas: number }> {
  const now = admin.firestore.Timestamp.now();
  let expiradas = 0;

  const snap = await db
    .collection("empresas")
    .where("saasBilling.assinaturaStatus", "==", "ativa")
    .limit(200)
    .get();

  for (const doc of snap.docs) {
    const billing = (doc.data().saasBilling ?? {}) as Record<string, unknown>;
    const exp = billing.assinaturaExpiraEm as admin.firestore.Timestamp | undefined;
    if (!exp || exp.toMillis() > now.toMillis()) continue;

    const plano = String(billing.planoContrato ?? "").trim().toLowerCase();
    if (plano !== "mensal" && plano !== "trimestral" && plano !== "anual") continue;

    await syncSaasBillingEmpresaEAdmins(
      db,
      doc.id,
      { assinaturaStatus: "vencida" },
      { assinaturaStatus: "vencida" },
    );
    expiradas++;
  }

  if (expiradas > 0) {
    logger.info("saas_expiracao_diaria", { expiradas });
  }
  return { expiradas };
}

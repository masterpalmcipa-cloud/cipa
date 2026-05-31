import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";

import { reembolsarPagamentoTotal } from "../saas/mercadopago_saas_client";
import { syncSaasBillingEmpresaEAdmins } from "../saas/saas_billing_sync";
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

function planoEhPro(plano: string): boolean {
  const p = plano.trim().toLowerCase();
  return p === "mensal" || p === "trimestral" || p === "anual";
}

export interface CancelarRenovacaoSaasResult {
  ok: boolean;
  /** Reembolso integral na garantia de 7 dias + volta ao plano grátis. */
  reembolsoGarantia?: boolean;
}

/**
 * - Dentro da garantia (7 dias após o primeiro pagamento Pro): reembolso total no Mercado Pago e downgrade para free.
 * - Fora disso: apenas marca renovação cancelada; acesso até assinaturaExpiraEm (modelo atual sem recorrência MP).
 */
export async function executarCancelarRenovacaoSaas(
  db: admin.firestore.Firestore,
  accessToken: string,
  uid: string,
): Promise<CancelarRenovacaoSaasResult> {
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
  const plano = String(billing.planoContrato ?? "").trim().toLowerCase();
  const status = String(billing.assinaturaStatus ?? "").trim().toLowerCase();
  const garantiaEfetuada = billing.garantiaReembolsoEfetuado === true;
  const paymentId = typeof billing.garantiaReembolsoPagamentoMpId === "string" ? billing.garantiaReembolsoPagamentoMpId.trim() : "";
  const garantiaAte = billing.garantiaReembolsoAte as admin.firestore.Timestamp | undefined;

  const now = admin.firestore.Timestamp.now();
  const dentroGarantia =
    !garantiaEfetuada &&
    paymentId.length > 0 &&
    garantiaAte != null &&
    now.toMillis() <= garantiaAte.toMillis() &&
    planoEhPro(plano) &&
    (status === "ativa" || status === "em_trial");

  if (dentroGarantia) {
    const res = await reembolsarPagamentoTotal(accessToken, paymentId);
    if (!res.ok) {
      logger.error("saas_garantia_reembolso_mp", { empresaId, paymentId, status: res.status });
      throw new HttpsError(
        "failed-precondition",
        "Não foi possível processar o reembolso no Mercado Pago. Tente novamente ou entre em contato com o suporte.",
      );
    }

    const trialFimPassado = admin.firestore.Timestamp.fromMillis(now.toMillis() - 120_000);

    const empPatch: Record<string, unknown> = {
      "saasBilling.planoContrato": "free",
      "saasBilling.assinaturaStatus": "em_trial",
      "saasBilling.trialFim": trialFimPassado,
      "saasBilling.assinaturaExpiraEm": admin.firestore.FieldValue.delete(),
      "saasBilling.garantiaReembolsoEfetuado": true,
      "saasBilling.garantiaReembolsoEm": admin.firestore.FieldValue.serverTimestamp(),
      "saasBilling.garantiaReembolsoAte": admin.firestore.FieldValue.delete(),
      "saasBilling.garantiaReembolsoPagamentoMpId": admin.firestore.FieldValue.delete(),
      "saasBilling.renovacaoCancelada": false,
      "saasBilling.filiaisSlotsPagos": 0,
      "saasBilling.updatedAt": admin.firestore.FieldValue.serverTimestamp(),
    };

    await db.runTransaction(async (tx) => {
      const fresh = await tx.get(empRef);
      if (!fresh.exists) return;
      const b = (fresh.data()?.saasBilling ?? {}) as Record<string, unknown>;
      if (b.garantiaReembolsoEfetuado === true) {
        return;
      }
      tx.update(empRef, empPatch);

      const buyerUid = typeof b.ownerUserId === "string" ? b.ownerUserId.trim() : "";
      const uids = new Set<string>();
      if (buyerUid) uids.add(buyerUid);
      uids.add(uid);

      for (const u of uids) {
        const uRef = db.collection("usuarios_admin").doc(u);
        const uSnap = await tx.get(uRef);
        if (!uSnap.exists) continue;
        if (adminEmpresaId(uSnap.data()) !== empresaId) continue;
        tx.update(uRef, {
          planoContrato: "free",
          assinaturaStatus: "em_trial",
          trialFim: trialFimPassado,
          assinaturaExpiraEm: admin.firestore.FieldValue.delete(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      }
    });

    logger.info("saas_garantia_reembolso_ok", { empresaId, paymentId, uid });
    return { ok: true, reembolsoGarantia: true };
  }

  if (status !== "ativa" && status !== "em_trial") {
    throw new HttpsError(
      "failed-precondition",
      "Só é possível cancelar renovação quando há assinatura ativa ou período de teste em andamento.",
    );
  }

  await syncSaasBillingEmpresaEAdmins(
    db,
    empresaId,
    {
      renovacaoCancelada: true,
      renovacaoCanceladaEm: admin.firestore.FieldValue.serverTimestamp(),
    },
    undefined,
    [uid],
  );

  logger.info("saas_renovacao_cancelada", { empresaId, uid });
  return { ok: true, reembolsoGarantia: false };
}

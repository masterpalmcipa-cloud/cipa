import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";

import { processarEventoWebhookPagamentoSaas } from "./saas_payment_apply";
import { logger } from "../utils/logger";

const MASTERPALM_DONO_EMAIL = "masterpalm26@gmail.com";

export interface ReconciliarPagamentoSaasPayload {
  paymentId?: string;
  cobrancaId?: string;
}

function adminEmpresaId(data: admin.firestore.DocumentData | undefined): string {
  if (!data) return "";
  const s = data.empresaId;
  if (typeof s === "string" && s.trim()) return s.trim();
  return "";
}

function podeReconciliar(role: string, email: string | undefined): boolean {
  const em = (email ?? "").trim().toLowerCase();
  if (em === MASTERPALM_DONO_EMAIL) return true;
  return role === "admin" || role === "dono";
}

export async function executarReconciliarPagamentoSaas(
  db: admin.firestore.Firestore,
  mpAccessToken: string,
  uid: string,
  data: ReconciliarPagamentoSaasPayload,
): Promise<Record<string, unknown>> {
  const paymentIdIn = data.paymentId?.trim() ?? "";
  const cobrancaIdIn = data.cobrancaId?.trim() ?? "";
  if (!paymentIdIn && !cobrancaIdIn) {
    throw new HttpsError("invalid-argument", "Informe paymentId ou cobrancaId.");
  }

  const admSnap = await db.collection("usuarios_admin").doc(uid).get();
  if (!admSnap.exists) {
    throw new HttpsError("permission-denied", "Sem cadastro administrativo.");
  }
  const adm = admSnap.data() as { ativo?: boolean; role?: string; email?: string; empresaId?: string };
  if (adm.ativo !== true || !podeReconciliar(String(adm.role ?? ""), adm.email)) {
    throw new HttpsError("permission-denied", "Sem permissão para reconciliar pagamentos.");
  }

  const empresaIdAdmin = adminEmpresaId(adm);
  if (!empresaIdAdmin) {
    throw new HttpsError("failed-precondition", "Usuário sem empresa.");
  }

  let paymentId = paymentIdIn;
  if (!paymentId && cobrancaIdIn) {
    const cSnap = await db.collection("cobrancas_saas").doc(cobrancaIdIn).get();
    if (!cSnap.exists) {
      throw new HttpsError("not-found", "Cobrança não encontrada.");
    }
    const cd = cSnap.data() as { empresaId?: string; paymentId?: string };
    if (String(cd.empresaId ?? "").trim() !== empresaIdAdmin) {
      throw new HttpsError("permission-denied", "Cobrança de outra empresa.");
    }
    paymentId = typeof cd.paymentId === "string" ? cd.paymentId.trim() : "";
    if (!paymentId) {
      throw new HttpsError("failed-precondition", "Cobrança ainda sem paymentId do Mercado Pago.");
    }
  }

  const result = await processarEventoWebhookPagamentoSaas(db, mpAccessToken, paymentId);
  if (result.erro) {
    throw new HttpsError("failed-precondition", "Não foi possível consultar o pagamento no Mercado Pago.");
  }

  logger.info("saas_reconciliar_ok", {
    paymentId: paymentId.slice(0, 24),
    empresaId: empresaIdAdmin,
    ignorado: result.ignorado,
    jaProcessado: result.jaProcessado,
  });

  return {
    ok: true,
    paymentId,
    jaProcessado: result.jaProcessado === true,
    ignorado: result.ignorado ?? null,
  };
}

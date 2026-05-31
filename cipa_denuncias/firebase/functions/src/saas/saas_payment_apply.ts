import * as admin from "firebase-admin";

import { buscarPagamentoMp } from "./mercadopago_saas_client";
import {
  duracaoAssinaturaMs,
  SAAS_DIAS_TRIAL,
  type SaasPlanoContrato,
  type SaasProdutoCheckout,
} from "./saas_constants";
import { logger } from "../utils/logger";
import { syncSaasBillingEmpresaEAdmins } from "./saas_billing_sync";

function asString(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

function adminEmpresaId(data: admin.firestore.DocumentData | undefined): string {
  if (!data) return "";
  const s = data.empresaId;
  if (typeof s === "string" && s.trim()) return s.trim();
  const leg = data.empresaIds;
  if (Array.isArray(leg) && leg.length > 0) return String(leg[0]).trim();
  return "";
}

/**
 * Processa pagamento aprovado (idempotente via coleção saas_mp_processed).
 */
export async function processarPagamentoSaasSeAprovado(
  db: admin.firestore.Firestore,
  accessToken: string,
  paymentId: string,
): Promise<{ ok: boolean; jaProcessado?: boolean; ignorado?: string }> {
  const pid = paymentId.trim();
  if (!pid) return { ok: true, ignorado: "empty_id" };

  const processedRef = db.collection("saas_mp_processed").doc(pid);
  const existingProc = await processedRef.get();
  if (existingProc.exists) {
    return { ok: true, jaProcessado: true };
  }

  const pay = await buscarPagamentoMp(accessToken, pid);
  if (!pay) {
    return { ok: true, ignorado: "payment_fetch_failed" };
  }

  const status = asString(pay.status).toLowerCase();
  if (status !== "approved") {
    return { ok: true, ignorado: `status_${status || "unknown"}` };
  }

  const meta = (pay.metadata ?? {}) as Record<string, unknown>;
  const empresaId = asString(meta.saasEmpresaId);
  const tipo = asString(meta.saasTipo).toLowerCase() as SaasProdutoCheckout;
  const cobrancaId = asString(meta.saasCobrancaId);

  if (!empresaId || !tipo) {
    const ext = asString(pay.external_reference);
    logger.warn("saas_payment sem metadata", { pid, ext });
    return { ok: true, ignorado: "missing_metadata" };
  }

  const tiposPlan: SaasProdutoCheckout[] = ["mensal", "trimestral", "anual"];
  const tiposOk: SaasProdutoCheckout[] = [...tiposPlan, "filial_extra"];
  if (!tiposOk.includes(tipo)) {
    return { ok: true, ignorado: "tipo_invalido" };
  }

  await db.runTransaction(async (tx) => {
    const pSnap = await tx.get(processedRef);
    if (pSnap.exists) return;

    const empRef = db.collection("empresas").doc(empresaId);
    const empSnap = await tx.get(empRef);
    if (!empSnap.exists) {
      tx.set(processedRef, {
        empresaId,
        tipo,
        paymentId: pid,
        skipped: true,
        motivo: "empresa_not_found",
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      return;
    }

    const now = admin.firestore.Timestamp.now();

    if (tipo === "filial_extra") {
      const b = (empSnap.data()?.saasBilling ?? {}) as Record<string, unknown>;
      const slots = typeof b.filiaisSlotsPagos === "number" ? b.filiaisSlotsPagos : 0;
      const unidadeIdMeta = asString(meta.saasUnidadeId);

      if (unidadeIdMeta) {
        const uRef = empRef.collection("unidades").doc(unidadeIdMeta);
        const uSnap = await tx.get(uRef);
        if (!uSnap.exists) {
          logger.warn("saas_filial_extra_unidade_inexistente", { empresaId, unidadeId: unidadeIdMeta, paymentId: pid });
        } else {
          const ud = uSnap.data() ?? {};
          const st = String(ud.statusFilial ?? "").trim().toLowerCase();
          const act = String(ud.activationType ?? "").trim().toLowerCase();
          const jaAtivaExtra =
            ud.ativo === true && st === "ativa" && act === "paid_extra";

          if (jaAtivaExtra) {
            // Idempotência / reprocessamento: não incrementa slot de novo.
          } else if (st === "pendente_pagamento" && act === "paid_extra_pending") {
            tx.update(uRef, {
              ativo: true,
              statusFilial: "ativa",
              activationType: "paid_extra",
              activatedAt: now,
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            });
            tx.update(empRef, {
              "saasBilling.filiaisSlotsPagos": slots + 1,
              "saasBilling.updatedAt": admin.firestore.FieldValue.serverTimestamp(),
            });
          } else {
            logger.warn("saas_filial_extra_estado_inesperado", {
              empresaId,
              unidadeId: unidadeIdMeta,
              st,
              act,
              paymentId: pid,
            });
          }
        }
      } else {
        // Legado: checkout sem filial vinculada — apenas incrementa slot pago.
        tx.update(empRef, {
          "saasBilling.filiaisSlotsPagos": slots + 1,
          "saasBilling.updatedAt": admin.firestore.FieldValue.serverTimestamp(),
        });
      }
    } else {
      const plano = tipo as SaasPlanoContrato;
      const billing = (empSnap.data()?.saasBilling ?? {}) as Record<string, unknown>;
      const bonusJa = billing.primeiroPagamentoProBonusAplicado === true;
      const trialMs = SAAS_DIAS_TRIAL * 24 * 60 * 60 * 1000;
      let expMs = now.toMillis() + duracaoAssinaturaMs(plano);
      if (!bonusJa) {
        expMs += trialMs;
      }
      const expira = admin.firestore.Timestamp.fromMillis(expMs);

      const buyerUid = asString(meta.saasUid);
      const ownerUid = asString(billing.ownerUserId);

      const empPatch: Record<string, unknown> = {
        "saasBilling.planoContrato": plano,
        "saasBilling.assinaturaStatus": "ativa",
        "saasBilling.assinaturaExpiraEm": expira,
        "saasBilling.onboardingPlanoPendente": false,
        "saasBilling.primeiroPagamentoProBonusAplicado": true,
        "saasBilling.updatedAt": admin.firestore.FieldValue.serverTimestamp(),
      };
      if (!bonusJa) {
        empPatch["saasBilling.garantiaReembolsoAte"] = admin.firestore.Timestamp.fromMillis(
          now.toMillis() + trialMs,
        );
        empPatch["saasBilling.garantiaReembolsoPagamentoMpId"] = pid;
        empPatch["saasBilling.garantiaReembolsoEfetuado"] = false;
      }
      if (!ownerUid && buyerUid) {
        empPatch["saasBilling.ownerUserId"] = buyerUid;
      }
      if (billing.filiaisSlotsPagos === undefined || billing.filiaisSlotsPagos === null) {
        empPatch["saasBilling.filiaisSlotsPagos"] = 0;
      }
      tx.update(empRef, empPatch);

      const ownerUidResolved = ownerUid || buyerUid;
      const uids = new Set<string>();
      if (ownerUidResolved) uids.add(ownerUidResolved);
      if (buyerUid) uids.add(buyerUid);

      for (const u of uids) {
        const uRef = db.collection("usuarios_admin").doc(u);
        const uSnap = await tx.get(uRef);
        if (!uSnap.exists) continue;
        if (adminEmpresaId(uSnap.data()) !== empresaId) continue;
        tx.update(uRef, {
          planoContrato: plano,
          assinaturaStatus: "ativa",
          assinaturaExpiraEm: expira,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      }
    }

    if (cobrancaId) {
      const cRef = db.collection("cobrancas_saas").doc(cobrancaId);
      const cSnap = await tx.get(cRef);
      if (cSnap.exists && asString((cSnap.data() as { empresaId?: string }).empresaId) === empresaId) {
        tx.update(cRef, {
          status: "aprovada",
          paymentId: pid,
          processedAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      }
    }

    tx.set(processedRef, {
      empresaId,
      tipo,
      paymentId: pid,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
  });

  logger.info("saas_payment_applied", { pid, empresaId, tipo });

  const empSnapAfter = await db.collection("empresas").doc(empresaId).get();
  const bAfter = (empSnapAfter.data()?.saasBilling ?? {}) as Record<string, unknown>;
  const slotsAfter = typeof bAfter.filiaisSlotsPagos === "number" ? bAfter.filiaisSlotsPagos : 0;
  if (tipo === "filial_extra") {
    await syncSaasBillingEmpresaEAdmins(
      db,
      empresaId,
      { filiaisSlotsPagos: slotsAfter },
      { filiaisSlotsPagos: slotsAfter },
      [asString(meta.saasUid)],
    );
  }

  return { ok: true };
}

function mapStatusCobranca(mpStatus: string): string | null {
  const s = mpStatus.toLowerCase();
  if (s === "pending" || s === "in_process" || s === "in_mediation") return "pendente_mp";
  if (s === "rejected" || s === "cancelled" || s === "failed") return "rejeitada";
  if (s === "refunded" || s === "charged_back") return "estornada";
  return null;
}

async function atualizarCobrancaPorStatusMp(
  db: admin.firestore.Firestore,
  cobrancaId: string,
  empresaId: string,
  paymentId: string,
  mpStatus: string,
): Promise<void> {
  const mapped = mapStatusCobranca(mpStatus);
  if (!mapped || !cobrancaId) return;
  const cRef = db.collection("cobrancas_saas").doc(cobrancaId);
  const cSnap = await cRef.get();
  if (!cSnap.exists) return;
  if (asString((cSnap.data() as { empresaId?: string }).empresaId) !== empresaId) return;
  if ((cSnap.data() as { status?: string }).status === "aprovada") return;

  await cRef.update({
    status: mapped,
    paymentId,
    mpStatus: mpStatus.toLowerCase(),
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  });
}

/**
 * Processa notificação de pagamento (todos os status relevantes).
 * Aprovado: idempotência em saas_mp_processed. Demais: atualiza cobrancas_saas.
 */
export async function processarEventoWebhookPagamentoSaas(
  db: admin.firestore.Firestore,
  accessToken: string,
  paymentId: string,
): Promise<{ ok: boolean; jaProcessado?: boolean; ignorado?: string; erro?: string }> {
  const pid = paymentId.trim();
  if (!pid) return { ok: true, ignorado: "empty_id" };

  const pay = await buscarPagamentoMp(accessToken, pid);
  if (!pay) {
    return { ok: false, erro: "payment_fetch_failed" };
  }

  const status = asString(pay.status).toLowerCase();
  const meta = (pay.metadata ?? {}) as Record<string, unknown>;
  const empresaId = asString(meta.saasEmpresaId);
  const cobrancaId = asString(meta.saasCobrancaId);

  if (status === "approved") {
    return processarPagamentoSaasSeAprovado(db, accessToken, pid);
  }

  if (empresaId && cobrancaId) {
    await atualizarCobrancaPorStatusMp(db, cobrancaId, empresaId, pid, status);
  }

  return { ok: true, ignorado: `status_${status || "unknown"}` };
}

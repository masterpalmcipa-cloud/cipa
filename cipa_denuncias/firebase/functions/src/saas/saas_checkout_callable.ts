import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";

import { criarPreferenciaSaas } from "./mercadopago_saas_client";
import {
  precoProduto,
  tituloProduto,
  type SaasPlanoContrato,
  type SaasProdutoCheckout,
} from "./saas_constants";
import { logger } from "../utils/logger";

export interface CriarCheckoutSaasPayload {
  tipo?: string;
  /** URL base do app (ex.: https://meusite.web.app) para back_urls */
  appBaseUrl?: string;
  /** Obrigatório para `filial_extra`: documento em `empresas/{id}/unidades` em pré-cadastro. */
  unidadeId?: string;
}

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
 * HTTPS Callable: cria cobrança Checkout Pro (assinatura SaaS MasterPalm).
 */
export async function executarCriarCheckoutSaas(
  db: admin.firestore.Firestore,
  accessToken: string,
  webhookNotificationUrl: string,
  uid: string,
  data: CriarCheckoutSaasPayload,
): Promise<{ checkoutUrl: string; cobrancaId: string }> {
  const tipoRaw = typeof data.tipo === "string" ? data.tipo.trim().toLowerCase() : "";
  const tiposValidos = new Set<SaasProdutoCheckout>(["mensal", "trimestral", "anual", "filial_extra"]);
  if (!tiposValidos.has(tipoRaw as SaasProdutoCheckout)) {
    throw new HttpsError("invalid-argument", "Tipo de cobrança inválido.");
  }
  const tipo = tipoRaw as SaasProdutoCheckout;

  const adminSnap = await db.collection("usuarios_admin").doc(uid).get();
  if (!adminSnap.exists) {
    throw new HttpsError("permission-denied", "Sem cadastro administrativo.");
  }
  const adm = adminSnap.data();
  if (!podeGerenciarSaas(adm)) {
    throw new HttpsError("permission-denied", "Apenas administradores do tenant podem contratar planos.");
  }

  const empresaId = adminEmpresaId(adm);
  if (!empresaId) {
    throw new HttpsError("failed-precondition", "Usuário sem empresa vinculada.");
  }

  const empSnap = await db.collection("empresas").doc(empresaId).get();
  if (!empSnap.exists) {
    throw new HttpsError("not-found", "Empresa não encontrada.");
  }

  const billing = (empSnap.data()?.saasBilling ?? {}) as Record<string, unknown>;
  const planoAtual = typeof billing.planoContrato === "string" ? billing.planoContrato : "";
  const isFreeTenant =
    planoAtual === "free" || planoAtual === "" || planoAtual === "pendente_escolha";

  if (tipo === "filial_extra" && isFreeTenant) {
    throw new HttpsError(
      "failed-precondition",
      "Unidades adicionais pagas aplicam-se a contas com plano Pro.",
    );
  }

  let unidadeIdFilialExtra = "";
  if (tipo === "filial_extra") {
    unidadeIdFilialExtra = typeof data.unidadeId === "string" ? data.unidadeId.trim() : "";
    if (!unidadeIdFilialExtra) {
      throw new HttpsError(
        "invalid-argument",
        "Para taxa de filial adicional, informe a filial criada em Configuração (pré-cadastro).",
      );
    }
    const uRef = db.collection("empresas").doc(empresaId).collection("unidades").doc(unidadeIdFilialExtra);
    const uSnap = await uRef.get();
    if (!uSnap.exists) {
      throw new HttpsError("not-found", "Filial não encontrada.");
    }
    const ud = uSnap.data() ?? {};
    const st = typeof ud.statusFilial === "string" ? ud.statusFilial.trim().toLowerCase() : "";
    const act = typeof ud.activationType === "string" ? ud.activationType.trim().toLowerCase() : "";
    if (st !== "pendente_pagamento" || act !== "paid_extra_pending") {
      throw new HttpsError(
        "failed-precondition",
        "Esta filial não está aguardando pagamento de ativação.",
      );
    }
  }

  const preco = precoProduto(tipo);
  const title = tituloProduto(tipo);
  const cobrancaRef = db.collection("cobrancas_saas").doc();
  const cobrancaId = cobrancaRef.id;

  const externalReference = `saas_${empresaId}_${tipo}_${cobrancaId}`;

  let base = typeof data.appBaseUrl === "string" ? data.appBaseUrl.trim().replace(/\/+$/, "") : "";
  if (!base.startsWith("http://") && !base.startsWith("https://")) {
    base = "";
  }
  const backUrls =
    base !== ""
      ? tipo === "filial_extra"
        ? {
            success: `${base}/admin/configuracao?mp_filial=ok`,
            pending: `${base}/admin/configuracao?mp_filial=pending`,
            failure: `${base}/admin/configuracao?mp_filial=fail`,
          }
        : {
            success: `${base}/admin/assinatura?mp=ok`,
            pending: `${base}/admin/assinatura?mp=pending`,
            failure: `${base}/admin/assinatura?mp=fail`,
          }
      : undefined;

  const metadata: Record<string, string> = {
    saasEmpresaId: empresaId,
    saasTipo: tipo,
    saasUid: uid,
    saasCobrancaId: cobrancaId,
  };
  if (unidadeIdFilialExtra) {
    metadata.saasUnidadeId = unidadeIdFilialExtra;
  }

  const pref = await criarPreferenciaSaas({
    accessToken,
    title,
    unitPrice: preco,
    externalReference,
    metadata,
    notificationUrl: webhookNotificationUrl,
    backUrls,
  });

  const emulator = process.env.FUNCTIONS_EMULATOR === "true";
  const prodInit = pref.init_point?.trim() ?? "";
  const sandboxInit = pref.sandbox_init_point?.trim() ?? "";
  const checkoutUrl = prodInit || (emulator ? sandboxInit : "");
  if (!checkoutUrl) {
    if (!emulator && !prodInit && sandboxInit) {
      logger.error("saas_checkout_sandbox_em_producao", { empresaId, tipo });
      throw new HttpsError(
        "failed-precondition",
        "Checkout em modo sandbox detectado. Configure credenciais de produção no Mercado Pago.",
      );
    }
    throw new HttpsError("internal", "Checkout indisponível. Tente novamente.");
  }

  const preferenceId = pref.id ?? "";

  const cobrancaDoc: Record<string, unknown> = {
    empresaId,
    tipo,
    valor: preco,
    moeda: "BRL",
    status: "pendente",
    preferenceId,
    externalReference,
    criadoPorUid: uid,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };
  if (unidadeIdFilialExtra) {
    cobrancaDoc.filialId = unidadeIdFilialExtra;
  }
  await cobrancaRef.set(cobrancaDoc);

  if (unidadeIdFilialExtra) {
    await db
      .collection("empresas")
      .doc(empresaId)
      .collection("unidades")
      .doc(unidadeIdFilialExtra)
      .update({
        cobrancaSaasId: cobrancaId,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
  }

  logger.info("checkout_saas_criado", { empresaId, tipo, cobrancaId, unidadeId: unidadeIdFilialExtra || null });

  return { checkoutUrl, cobrancaId };
}

/** Garante espelho saasBilling na empresa a partir do perfil admin (legado sem bloco na empresa). */
export async function executarEspelharSaasBillingLegado(
  db: admin.firestore.Firestore,
  uid: string,
): Promise<{ ok: boolean; espelhado: boolean }> {
  const adminSnap = await db.collection("usuarios_admin").doc(uid).get();
  if (!adminSnap.exists) {
    throw new HttpsError("permission-denied", "Sem cadastro administrativo.");
  }
  const adm = adminSnap.data()!;
  if (!podeGerenciarSaas(adm)) {
    return { ok: true, espelhado: false };
  }
  const empresaId = adminEmpresaId(adm);
  if (!empresaId) return { ok: true, espelhado: false };

  const empRef = db.collection("empresas").doc(empresaId);
  const empSnap = await empRef.get();
  if (!empSnap.exists) return { ok: true, espelhado: false };

  const existing = empSnap.data()?.saasBilling;
  if (existing != null && typeof existing === "object") {
    return { ok: true, espelhado: false };
  }

  const plano = (adm.planoContrato as string | undefined)?.trim().toLowerCase() as SaasPlanoContrato;
  const planos: SaasPlanoContrato[] = ["free", "mensal", "trimestral", "anual"];
  const planoOk = planos.includes(plano) ? plano : "free";

  const patch: Record<string, unknown> = {
    "saasBilling.planoContrato": planoOk,
    "saasBilling.assinaturaStatus": adm.assinaturaStatus ?? (planoOk === "free" ? "gratuito" : "em_trial"),
    "saasBilling.trialInicio": adm.trialInicio ?? null,
    "saasBilling.trialFim": adm.trialFim ?? null,
    "saasBilling.assinaturaExpiraEm": adm.assinaturaExpiraEm ?? null,
    "saasBilling.filiaisSlotsPagos": typeof adm.filiaisSlotsPagos === "number" ? adm.filiaisSlotsPagos : 0,
    "saasBilling.ownerUserId": uid,
    "saasBilling.updatedAt": admin.firestore.FieldValue.serverTimestamp(),
  };

  await empRef.update(patch);
  return { ok: true, espelhado: true };
}

/** Preços SaaS MasterPalm (BRL) — Checkout Pro. */
export const SAAS_PRECO_MENSAL = 99.9;
export const SAAS_PRECO_TRIMESTRAL = 279.9;
export const SAAS_PRECO_ANUAL = 999.9;
export const SAAS_PRECO_FILIAL_EXTRA = 49.9;

export const SAAS_DIAS_TRIAL = 7;

export type SaasPlanoContrato = "free" | "mensal" | "trimestral" | "anual" | "pendente_escolha";
export type SaasAssinaturaStatus =
  | "gratuito"
  | "em_trial"
  | "ativa"
  | "vencida"
  | "pendente"
  | "pendente_escolha";

export type SaasProdutoCheckout =
  | "mensal"
  | "trimestral"
  | "anual"
  | "filial_extra";

export function precoProduto(tipo: SaasProdutoCheckout): number {
  switch (tipo) {
    case "mensal":
      return SAAS_PRECO_MENSAL;
    case "trimestral":
      return SAAS_PRECO_TRIMESTRAL;
    case "anual":
      return SAAS_PRECO_ANUAL;
    case "filial_extra":
      return SAAS_PRECO_FILIAL_EXTRA;
    default:
      return 0;
  }
}

export function tituloProduto(tipo: SaasProdutoCheckout): string {
  switch (tipo) {
    case "mensal":
      return "MasterPalm CIPA — Plano Pro Mensal";
    case "trimestral":
      return "MasterPalm CIPA — Plano Pro Trimestral";
    case "anual":
      return "MasterPalm CIPA — Plano Pro Anual";
    case "filial_extra":
      return "MasterPalm CIPA — Taxa única de ativação (unidade adicional)";
    default:
      return "MasterPalm CIPA";
  }
}

/** Duração da assinatura após pagamento aprovado (ms). */
export function duracaoAssinaturaMs(plano: SaasPlanoContrato): number {
  const d = 24 * 60 * 60 * 1000;
  switch (plano) {
    case "mensal":
      return 30 * d;
    case "trimestral":
      return 90 * d;
    case "anual":
      return 365 * d;
    case "pendente_escolha":
    case "free":
      return 0;
    default:
      return 0;
  }
}

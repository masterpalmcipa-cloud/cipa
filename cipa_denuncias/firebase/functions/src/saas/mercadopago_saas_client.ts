import { logger } from "../utils/logger";

export interface MpPreferenceResponse {
  id?: string;
  init_point?: string;
  sandbox_init_point?: string;
}

/**
 * Cria preferência Checkout Pro (cobrança recebida na conta do MasterPalm — token SaaS).
 */
export async function criarPreferenciaSaas(params: {
  accessToken: string;
  title: string;
  unitPrice: number;
  externalReference: string;
  metadata: Record<string, string>;
  notificationUrl: string;
  backUrls?: { success?: string; pending?: string; failure?: string };
}): Promise<MpPreferenceResponse> {
  const body: Record<string, unknown> = {
    items: [
      {
        title: params.title,
        quantity: 1,
        currency_id: "BRL",
        unit_price: params.unitPrice,
      },
    ],
    external_reference: params.externalReference,
    metadata: params.metadata,
    notification_url: params.notificationUrl,
  };

  if (params.backUrls && (params.backUrls.success || params.backUrls.pending || params.backUrls.failure)) {
    body.back_urls = {
      success: params.backUrls.success ?? params.backUrls.pending ?? "https://www.mercadopago.com.br",
      pending: params.backUrls.pending ?? params.backUrls.success,
      failure: params.backUrls.failure ?? params.backUrls.success,
    };
    body.auto_return = "approved";
  }

  const res = await fetch("https://api.mercadopago.com/checkout/preferences", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${params.accessToken}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  });

  const text = await res.text();
  if (!res.ok) {
    logger.warn("MP preference erro", { status: res.status, text: text.slice(0, 400) });
    throw new Error(`Mercado Pago: falha ao criar preferência (${res.status})`);
  }

  try {
    return JSON.parse(text) as MpPreferenceResponse;
  } catch {
    throw new Error("Mercado Pago: resposta inválida");
  }
}

export async function buscarPagamentoMp(
  accessToken: string,
  paymentId: string,
): Promise<Record<string, unknown> | null> {
  const id = paymentId.trim();
  if (!id) return null;
  const res = await fetch(`https://api.mercadopago.com/v1/payments/${encodeURIComponent(id)}`, {
    headers: { Authorization: `Bearer ${accessToken}` },
  });
  const text = await res.text();
  if (!res.ok) {
    logger.warn("MP buscar pagamento", { status: res.status, id });
    return null;
  }
  try {
    return JSON.parse(text) as Record<string, unknown>;
  } catch {
    return null;
  }
}

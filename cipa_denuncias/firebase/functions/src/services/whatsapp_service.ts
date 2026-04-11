import type { WhatsappEnv } from "../config/env";
import type { WhatsappGraphErrorBody, WhatsappGraphSuccessResponse, WhatsappTextMessageRequest } from "../types/whatsapp_types";
import { WhatsappApiError } from "../types/whatsapp_types";
import { logger } from "../utils/logger";

const MAX_BODY_LENGTH = 4096;

/**
 * Cliente HTTP para envio de mensagens de texto via WhatsApp Cloud API.
 * Não persiste estado; apenas transporte e erros tipados.
 */
export class WhatsAppService {
  constructor(private readonly env: WhatsappEnv) {}

  /**
   * Envia mensagem de texto para um número em formato E.164 (somente dígitos, com DDI).
   */
  async sendTextMessage(toE164: string, body: string): Promise<{ responseJson: string; messageId?: string }> {
    const trimmed = body.length > MAX_BODY_LENGTH ? `${body.slice(0, MAX_BODY_LENGTH - 20)}\n…(truncado)` : body;

    const url = `https://graph.facebook.com/${this.env.apiVersion}/${this.env.phoneNumberId}/messages`;
    const payload: WhatsappTextMessageRequest = {
      messaging_product: "whatsapp",
      to: toE164,
      type: "text",
      text: { preview_url: false, body: trimmed },
    };

    logger.debug("POST Graph messages", { url: url.replace(this.env.phoneNumberId, "<phoneId>") });

    const res = await fetch(url, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${this.env.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(payload),
    });

    const raw = await res.text();
    if (!res.ok) {
      let graph: WhatsappGraphErrorBody | undefined;
      try {
        graph = JSON.parse(raw) as WhatsappGraphErrorBody;
      } catch {
        /* texto não-JSON */
      }
      throw new WhatsappApiError(
        `WhatsApp API HTTP ${res.status}`,
        res.status,
        raw,
        graph,
      );
    }

    let parsed: WhatsappGraphSuccessResponse | undefined;
    try {
      parsed = JSON.parse(raw) as WhatsappGraphSuccessResponse;
    } catch {
      /* ignore */
    }
    const messageId = parsed?.messages?.[0]?.id;

    return { responseJson: raw, messageId };
  }
}

/** Estilo funcional — delega para [WhatsAppService]. */
export async function sendWhatsAppMessage(
  env: WhatsappEnv,
  toE164: string,
  body: string,
): Promise<{ responseJson: string; messageId?: string }> {
  return new WhatsAppService(env).sendTextMessage(toE164, body);
}

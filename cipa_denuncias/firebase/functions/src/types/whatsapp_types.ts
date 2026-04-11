/** Contratos mínimos da WhatsApp Cloud API (Graph). Documentação: developers.facebook.com/docs/whatsapp/cloud-api */

export interface WhatsappTextMessageRequest {
  messaging_product: "whatsapp";
  to: string;
  type: "text";
  text: {
    preview_url: boolean;
    body: string;
  };
}

export interface WhatsappGraphSuccessResponse {
  messaging_product: string;
  contacts?: Array<{ input: string; wa_id: string }>;
  messages?: Array<{ id: string }>;
}

export interface WhatsappGraphErrorBody {
  error?: {
    message: string;
    type: string;
    code: number;
    error_subcode?: number;
    fbtrace_id?: string;
  };
}

export class WhatsappApiError extends Error {
  readonly httpStatus: number;
  readonly body: string;
  readonly graph?: WhatsappGraphErrorBody;

  constructor(
    message: string,
    httpStatus: number,
    body: string,
    graph?: WhatsappGraphErrorBody,
  ) {
    super(message);
    this.name = "WhatsappApiError";
    this.httpStatus = httpStatus;
    this.body = body;
    this.graph = graph;
  }
}

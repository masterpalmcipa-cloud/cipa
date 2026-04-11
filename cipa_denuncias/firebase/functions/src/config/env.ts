/**
 * Configuração WhatsApp Cloud API (valores vindos de Secrets no deploy ou do emulador).
 */
export interface WhatsappEnv {
  token: string;
  phoneNumberId: string;
  apiVersion: string;
}

export function createWhatsappEnv(
  token: string,
  phoneNumberId: string,
  apiVersion = "v21.0",
): WhatsappEnv {
  const t = token.trim();
  const p = phoneNumberId.trim();
  const v = apiVersion.trim() || "v21.0";
  if (!t || !p) {
    throw new Error("WHATSAPP_TOKEN e WHATSAPP_PHONE_NUMBER_ID são obrigatórios.");
  }
  return { token: t, phoneNumberId: p, apiVersion: v };
}

/** Emulador / scripts locais com variáveis em process.env */
export function loadWhatsappEnvFromProcess(): WhatsappEnv {
  return createWhatsappEnv(
    process.env.WHATSAPP_TOKEN ?? "",
    process.env.WHATSAPP_PHONE_NUMBER_ID ?? "",
    process.env.WHATSAPP_API_VERSION,
  );
}

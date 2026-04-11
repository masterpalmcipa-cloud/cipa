import type { Firestore } from "firebase-admin/firestore";

import type { WhatsappEnv } from "../config/env";
import { createWhatsappEnv } from "../config/env";
import { logger } from "../utils/logger";

const CONFIG_DOC = "config";

export interface WhatsappGlobalFallback {
  token: string;
  phoneId: string;
  apiVersion: string;
}

/**
 * Lê credenciais da WhatsApp Cloud API **da empresa** (`integracao_whatsapp/config`).
 * Se ausentes ou incompletas, usa [globalFallback] (segredos WHATSAPP_* da plataforma — legado).
 * Cada tenant pode cadastrar o próprio app Meta; a cobrança de uso fica na conta WABA deles.
 */
export async function resolveWhatsappEnvForEmpresa(
  db: Firestore,
  empresaId: string,
  globalFallback: WhatsappGlobalFallback | null,
): Promise<WhatsappEnv | null> {
  const eid = empresaId.trim();
  if (!eid) return null;

  try {
    const snap = await db
      .collection("empresas")
      .doc(eid)
      .collection("integracao_whatsapp")
      .doc(CONFIG_DOC)
      .get();

    if (snap.exists) {
      const d = snap.data() as {
        accessToken?: string;
        phoneNumberId?: string;
        apiVersion?: string;
      };
      const token = String(d.accessToken ?? "").trim();
      const phoneId = String(d.phoneNumberId ?? "").trim();
      const ver = String(d.apiVersion ?? "").trim() || "v21.0";
      if (token && phoneId) {
        logger.info("WhatsApp: usando credenciais da empresa", { empresaId: eid });
        return createWhatsappEnv(token, phoneId, ver);
      }
    }
  } catch (e: unknown) {
    logger.warn("WhatsApp: falha ao ler integracao_whatsapp da empresa", {
      empresaId: eid,
      msg: e instanceof Error ? e.message : String(e),
    });
  }

  if (globalFallback) {
    const t = globalFallback.token.trim();
    const p = globalFallback.phoneId.trim();
    if (t && p) {
      logger.info("WhatsApp: usando segredos globais (fallback plataforma)", { empresaId: eid });
      return createWhatsappEnv(t, p, globalFallback.apiVersion);
    }
  }

  return null;
}

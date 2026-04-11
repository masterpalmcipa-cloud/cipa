import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";

import { logger } from "../utils/logger";

/**
 * Quando `ENFORCE_APP_CHECK_CRITICAL=1` (ou `true`), callables críticas exigem App Check válido.
 * Nas callables v2, se `request.app` existe, o token já foi verificado pelo Firebase (Play Integrity / reCAPTCHA etc.).
 * Sem a variável de ambiente, ausência de App Check só é registrada em log (compatível com Web sem reCAPTCHA, dev).
 */
export function shouldEnforceAppCheckCritical(): boolean {
  const v = process.env.ENFORCE_APP_CHECK_CRITICAL?.trim().toLowerCase() ?? "";
  return v === "1" || v === "true" || v === "yes";
}

/**
 * Garante presença de App Check verificado quando a política de enforce está ativa.
 */
export function assertCriticalAppCheck(request: CallableRequest): void {
  const enforce = shouldEnforceAppCheckCritical();
  const uid = request.auth?.uid ?? null;

  if (!request.app) {
    if (enforce) {
      throw new HttpsError(
        "failed-precondition",
        "Não foi possível validar este aplicativo. Atualize o app ou tente novamente em alguns instantes.",
      );
    }
    logger.info("critical_app_check_sem_app", { uid });
    return;
  }

  if (request.app.alreadyConsumed === true) {
    logger.info("critical_app_check_token_ja_consumido", { uid });
  }
}

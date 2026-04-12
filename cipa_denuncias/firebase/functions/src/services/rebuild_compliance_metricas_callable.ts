import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";
import type { CallableRequest } from "firebase-functions/v2/https";

import { assertCriticalAppCheck } from "../security/critical_app_check";
import { rebuildComplianceMetricasDiariasForEmpresa } from "./compliance_metricas_diarias";
import { logger } from "../utils/logger";

const MASTERPALM_DONO_EMAIL = "masterpalm26@gmail.com";

function adminEmpresaId(data: admin.firestore.DocumentData | undefined): string {
  if (!data) return "";
  const s = data.empresaId;
  if (typeof s === "string" && s.trim()) return s.trim();
  const leg = data.empresaIds;
  if (Array.isArray(leg) && leg.length > 0) return String(leg[0]).trim();
  return "";
}

export interface RebuildComplianceMetricasPayload {
  empresaId?: string;
}

/**
 * Callable (admin autenticado): reconstrói `compliance_metricas_diarias` para o tenant.
 * Dono MasterPalm pode passar `empresaId` explícito; demais admins só o próprio tenant.
 */
export async function executarRebuildComplianceMetricasDiarias(
  db: admin.firestore.Firestore,
  request: CallableRequest,
  data: RebuildComplianceMetricasPayload,
): Promise<{ ok: boolean; denuncias: number; dias: number }> {
  assertCriticalAppCheck(request);
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Faça login no painel.");
  }

  const email = String(request.auth?.token?.email ?? "").trim().toLowerCase();
  const isDono = email === MASTERPALM_DONO_EMAIL;

  const admSnap = await db.collection("usuarios_admin").doc(uid).get();
  if (!admSnap.exists) {
    throw new HttpsError("permission-denied", "Perfil administrativo não encontrado.");
  }
  const adm = admSnap.data()!;
  const ownEid = adminEmpresaId(adm);
  const payloadEid = typeof data.empresaId === "string" ? data.empresaId.trim() : "";

  let target = "";
  if (isDono && payloadEid) {
    target = payloadEid;
  } else if (ownEid) {
    if (payloadEid && payloadEid !== ownEid) {
      throw new HttpsError("permission-denied", "empresaId não corresponde ao seu tenant.");
    }
    target = ownEid;
  }

  if (!target) {
    throw new HttpsError("invalid-argument", "empresaId ausente ou inválido.");
  }

  const res = await rebuildComplianceMetricasDiariasForEmpresa(db, target);
  logger.info("rebuild_compliance_metricas_ok", { uid, empresaId: target, ...res });
  return { ok: true, denuncias: res.denuncias, dias: res.dias };
}

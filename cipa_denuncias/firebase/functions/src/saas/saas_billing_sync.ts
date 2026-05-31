import * as admin from "firebase-admin";
import type { Firestore } from "firebase-admin/firestore";

import { logger } from "../utils/logger";

function adminEmpresaId(data: admin.firestore.DocumentData | undefined): string {
  if (!data) return "";
  const s = data.empresaId;
  if (typeof s === "string" && s.trim()) return s.trim();
  const leg = data.empresaIds;
  if (Array.isArray(leg) && leg.length > 0) return String(leg[0]).trim();
  return "";
}

export interface SyncUsuarioAdminBillingFields {
  planoContrato?: string;
  assinaturaStatus?: string;
  assinaturaExpiraEm?: admin.firestore.Timestamp | null;
  trialInicio?: admin.firestore.Timestamp | null;
  trialFim?: admin.firestore.Timestamp | null;
  filiaisSlotsPagos?: number;
}

/**
 * Atualiza `empresas.saasBilling` e espelha campos em `usuarios_admin` do tenant.
 */
export async function syncSaasBillingEmpresaEAdmins(
  db: Firestore,
  empresaId: string,
  empresaBillingPatch: Record<string, unknown>,
  usuarioFields?: SyncUsuarioAdminBillingFields,
  extraUids: string[] = [],
): Promise<void> {
  const eid = empresaId.trim();
  if (!eid) return;

  const empRef = db.collection("empresas").doc(eid);
  const empPatch: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(empresaBillingPatch)) {
    empPatch[`saasBilling.${k}`] = v;
  }
  empPatch["saasBilling.updatedAt"] = admin.firestore.FieldValue.serverTimestamp();

  await empRef.set(empPatch, { merge: true });

  if (!usuarioFields) return;

  const uids = new Set<string>(extraUids.filter(Boolean));
  const owner = empresaBillingPatch.ownerUserId;
  if (typeof owner === "string" && owner.trim()) uids.add(owner.trim());

  const admins = await db.collection("usuarios_admin").where("empresaId", "==", eid).limit(20).get();
  for (const doc of admins.docs) {
    uids.add(doc.id);
  }

  const userPatch: Record<string, unknown> = {
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };
  if (usuarioFields.planoContrato !== undefined) userPatch.planoContrato = usuarioFields.planoContrato;
  if (usuarioFields.assinaturaStatus !== undefined) userPatch.assinaturaStatus = usuarioFields.assinaturaStatus;
  if (usuarioFields.assinaturaExpiraEm === null) {
    userPatch.assinaturaExpiraEm = admin.firestore.FieldValue.delete();
  } else if (usuarioFields.assinaturaExpiraEm !== undefined) {
    userPatch.assinaturaExpiraEm = usuarioFields.assinaturaExpiraEm;
  }
  if (usuarioFields.trialInicio === null) {
    userPatch.trialInicio = admin.firestore.FieldValue.delete();
  } else if (usuarioFields.trialInicio !== undefined) {
    userPatch.trialInicio = usuarioFields.trialInicio;
  }
  if (usuarioFields.trialFim === null) {
    userPatch.trialFim = admin.firestore.FieldValue.delete();
  } else if (usuarioFields.trialFim !== undefined) {
    userPatch.trialFim = usuarioFields.trialFim;
  }
  if (usuarioFields.filiaisSlotsPagos !== undefined) {
    userPatch.filiaisSlotsPagos = usuarioFields.filiaisSlotsPagos;
  }

  for (const uid of uids) {
    const uRef = db.collection("usuarios_admin").doc(uid);
    const uSnap = await uRef.get();
    if (!uSnap.exists) continue;
    if (adminEmpresaId(uSnap.data()) !== eid) continue;
    await uRef.set(userPatch, { merge: true });
  }

  logger.info("saas_billing_sync_ok", { empresaId: eid, admins: uids.size });
}

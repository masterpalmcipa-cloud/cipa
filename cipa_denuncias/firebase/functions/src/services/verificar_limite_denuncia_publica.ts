import type { Firestore } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";

import { assertRateLimit, clientIpHashFromRequest } from "../security/rate_limit";

export interface VerificarLimiteDenunciaPayload {
  empresaId?: string;
  empresaSlug?: string;
}

export async function executarVerificarLimiteDenunciaPublica(
  db: Firestore,
  data: VerificarLimiteDenunciaPayload,
  clientIp?: string,
): Promise<{ ok: true }> {
  const empresaId = data.empresaId?.trim();
  const slug = data.empresaSlug?.trim();
  if (!empresaId && !slug) {
    throw new HttpsError("invalid-argument", "Informe empresaId ou empresaSlug.");
  }

  let eid = empresaId ?? "";
  if (!eid && slug) {
    const q = await db.collection("empresas").where("slug", "==", slug).where("ativo", "==", true).limit(1).get();
    if (q.empty) throw new HttpsError("not-found", "Canal indisponível.");
    eid = q.docs[0].id;
  }

  const ipHash = clientIpHashFromRequest(clientIp);
  await assertRateLimit(db, "denuncia_publica", `${eid}_${ipHash}`);
  return { ok: true };
}

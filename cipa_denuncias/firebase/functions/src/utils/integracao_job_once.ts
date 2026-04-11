import * as admin from "firebase-admin";

/**
 * Garante execução única por `jobId` na coleção `integracao_jobs` (transação).
 * Usado para idempotência em triggers Cloud Functions (retries do Firebase).
 */
export async function ensureIntegracaoJobOnce(
  db: admin.firestore.Firestore,
  jobId: string,
  payload: Record<string, unknown>,
): Promise<boolean> {
  const ref = db.collection("integracao_jobs").doc(jobId);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (snap.exists) return false;
    tx.create(ref, {
      ...payload,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    return true;
  });
}

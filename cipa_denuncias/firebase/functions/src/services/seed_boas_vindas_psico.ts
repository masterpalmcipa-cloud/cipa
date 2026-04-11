import * as admin from "firebase-admin";
import type { Firestore } from "firebase-admin/firestore";

import type { EmpresaDoc } from "../types/firestore_docs";
import { logger } from "../utils/logger";

function buildTextoBoasVindas(emp: EmpresaDoc): string {
  const custom = String(emp.psicoTextoBoasVindas ?? "").trim();
  if (custom.length > 0) {
    return custom.slice(0, 4000);
  }

  let h = 48;
  const raw = emp.psicoPrazoRespostaHoras;
  if (typeof raw === "number" && Number.isFinite(raw) && raw > 0) {
    h = Math.min(168, Math.floor(raw));
  }

  const nomeEmpresa = String(emp.nome ?? "").trim() || "sua organização";

  let texto = [
    `Olá! Você está em um espaço anônimo de apoio psicológico de ${nomeEmpresa}.`,
    "",
    `Uma psicóloga ou psicólogo costuma responder em até ${h} horas úteis, conforme a fila e a disponibilidade da equipe.`,
    "",
    "Enquanto isso, pode escrever com calma o que está sentindo — ninguém aqui vai julgar.",
  ].join("\n");

  if (emp.psicoIaHabilitado === true) {
    texto += [
      "",
      "Se a empresa habilitou, você também pode usar a aba “Apoio com IA”: é um assistente automatizado de escuta, não substitui o atendimento humano.",
    ].join("\n");
  }

  return texto.slice(0, 4000);
}

/**
 * Primeira mensagem da sessão (autor sistema): prazo e tom acolhedor.
 * Só grava se a subcoleção mensagens estiver vazia (evita duplicar em reprocessamentos).
 */
export async function seedBoasVindasPsico(db: Firestore, sessionId: string): Promise<void> {
  const sessRef = db.collection("psico_sessoes").doc(sessionId);
  const snap = await sessRef.get();
  if (!snap.exists) {
    logger.warn("seedBoasVindasPsico: sessão inexistente", { sessionId });
    return;
  }

  const msgCol = sessRef.collection("mensagens");
  const existing = await msgCol.limit(1).get();
  if (!existing.empty) {
    return;
  }

  const data = snap.data() as { empresaId?: string };
  const empresaId = String(data.empresaId ?? "").trim();
  if (!empresaId) {
    logger.warn("seedBoasVindasPsico: sem empresaId", { sessionId });
    return;
  }

  const empSnap = await db.collection("empresas").doc(empresaId).get();
  if (!empSnap.exists) {
    logger.warn("seedBoasVindasPsico: empresa não encontrada", { empresaId, sessionId });
    return;
  }

  const emp = empSnap.data() as EmpresaDoc;
  if (emp.ativo === false) {
    return;
  }

  const texto = buildTextoBoasVindas(emp);

  await msgCol.add({
    texto,
    autor: "sistema",
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
  });
  await sessRef.update({
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  });
  logger.info("seedBoasVindasPsico: ok", { sessionId, empresaId });
}

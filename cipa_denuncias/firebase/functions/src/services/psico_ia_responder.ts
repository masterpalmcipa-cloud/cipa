import * as admin from "firebase-admin";
import type { Firestore } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";

import type { EmpresaDoc } from "../types/firestore_docs";
import { logger } from "../utils/logger";
import { validarAccessTokenVisitante } from "./psico_pin_security";
import {
  PSICO_IA_MAX_OUTPUT_TOKENS,
  PSICO_IA_MODELO_PADRAO,
  PSICO_IA_TEMPERATURA_PADRAO,
  textoInstrucaoSistemaPadrao,
  textoRegraEncaminhamentoRhEmpresa,
} from "./psico_ia_assistente";

export interface PsicoIaResponderPayload {
  sessionId?: string;
  empresaSlug?: string;
  textoUsuario?: string;
  /** Token emitido após criar sessão ou validar PIN (não expõe pinHash). */
  accessToken?: string;
}

interface GeminiResponse {
  candidates?: Array<{
    content?: { parts?: Array<{ text?: string }> };
  }>;
}

function sanitizeModelId(raw: string | undefined | null): string | null {
  const s = String(raw ?? "").trim();
  if (!s) return null;
  if (!/^[a-zA-Z0-9._-]+$/.test(s)) return null;
  return s.slice(0, 80);
}

function clampTemperature(raw: unknown): number | null {
  if (raw == null || typeof raw !== "number" || !Number.isFinite(raw)) return null;
  if (raw < 0 || raw > 2) return null;
  return raw;
}

/**
 * Migra IDs antigos: 1.5 saiu da API (404); 2.0 está deprecated e teve cota 0 no free tier em alguns projetos.
 */
function resolveGeminiModelForRequest(emp: EmpresaDoc): string {
  let id = sanitizeModelId(emp.psicoIaModelo) ?? PSICO_IA_MODELO_PADRAO;
  if (id === "gemini-1.5-flash" || id === "gemini-2.0-flash" || id === "gemini-2.0-flash-lite") {
    logger.info("psico_ia: modelo legado substituído por gemini-2.5-flash", { anterior: id });
    id = "gemini-2.5-flash";
  }
  return id;
}

export async function executarPsicoIaResponder(
  db: Firestore,
  apiKey: string,
  data: PsicoIaResponderPayload,
): Promise<{ ok: true }> {
  const sessionId = data.sessionId?.trim();
  const empresaSlug = data.empresaSlug?.trim();
  const textoUsuario = data.textoUsuario?.trim();
  const accessToken = data.accessToken?.trim();
  if (!sessionId || !empresaSlug || !textoUsuario || !accessToken) {
    throw new HttpsError("invalid-argument", "Informe sessionId, empresaSlug, textoUsuario e accessToken.");
  }

  const sessRef = db.collection("psico_sessoes").doc(sessionId);
  const sessSnap = await sessRef.get();
  if (!sessSnap.exists) {
    throw new HttpsError("not-found", "Sessão não encontrada.");
  }

  const sessRaw = sessSnap.data() as Record<string, unknown>;
  if (!validarAccessTokenVisitante(sessRaw, accessToken)) {
    throw new HttpsError("permission-denied", "Acesso expirado. Entre de novo com protocolo e PIN.");
  }

  const sess = sessRaw as { empresaId?: string; empresaSlug?: string; status?: string };
  if (sess.status === "encerrada") {
    throw new HttpsError("failed-precondition", "Esta conversa foi encerrada.");
  }
  if (String(sess.empresaSlug ?? "").trim() !== empresaSlug) {
    throw new HttpsError("permission-denied", "O canal não corresponde a esta sessão.");
  }

  const empresaId = String(sess.empresaId ?? "").trim();
  if (!empresaId) {
    throw new HttpsError("failed-precondition", "Sessão sem empresa.");
  }

  const empSnap = await db.collection("empresas").doc(empresaId).get();
  if (!empSnap.exists) {
    throw new HttpsError("not-found", "Empresa não encontrada.");
  }

  const emp = empSnap.data() as EmpresaDoc;
  if (emp.ativo === false) {
    throw new HttpsError("failed-precondition", "Canal inativo.");
  }
  if (emp.psicoIaHabilitado !== true) {
    throw new HttpsError(
      "failed-precondition",
      "O apoio com IA não está habilitado para esta empresa.",
    );
  }

  const key = apiKey.trim();
  if (!key) {
    throw new HttpsError(
      "failed-precondition",
      "O assistente de IA ainda não foi configurado no servidor (defina o segredo GEMINI_API_KEY).",
    );
  }

  const reply = await callGemini(key, textoUsuario, emp);

  await sessRef.collection("mensagens").add({
    texto: reply,
    autor: "ia",
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
  });
  await sessRef.update({
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  });

  return { ok: true };
}

function sleepMs(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

const MSG_GEMINI_SOBRECARGA =
  "O assistente de IA está temporariamente sobrecarregado. Aguarde um minuto e tente de novo, ou use o canal com psicólogo(a).";

async function callGemini(apiKey: string, userText: string, emp: EmpresaDoc): Promise<string> {
  const model = resolveGeminiModelForRequest(emp);
  const url = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${encodeURIComponent(apiKey)}`;

  const custom = String(emp.psicoIaPromptSistema ?? "").trim();
  const sufixoRh = `\n\n${textoRegraEncaminhamentoRhEmpresa()}`;
  const limiteTotal = 12000;
  const main =
    custom.length > 0
      ? custom.slice(0, Math.max(0, limiteTotal - sufixoRh.length))
      : textoInstrucaoSistemaPadrao().slice(0, Math.max(0, limiteTotal - sufixoRh.length));
  const systemInstruction = (main + sufixoRh).slice(0, limiteTotal);

  const t = clampTemperature(emp.psicoIaTemperatura);
  const temperature = t ?? PSICO_IA_TEMPERATURA_PADRAO;

  const body = {
    systemInstruction: { parts: [{ text: systemInstruction }] },
    contents: [{ role: "user", parts: [{ text: userText }] }],
    generationConfig: {
      temperature,
      maxOutputTokens: PSICO_IA_MAX_OUTPUT_TOKENS,
    },
  };

  const maxAttempts = 3;
  let lastStatus = 0;
  let lastErrSnippet = "";

  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    const res = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    });

    if (res.ok) {
      const json = (await res.json()) as GeminiResponse;
      const parts = json.candidates?.[0]?.content?.parts;
      const text = (parts ?? []).map((p) => p.text ?? "").join("").trim();
      if (!text) {
        logger.error("Gemini resposta vazia", { raw: JSON.stringify(json).slice(0, 600), model });
        throw new HttpsError("internal", "Resposta vazia do assistente. Reformule a mensagem.");
      }
      return text.slice(0, 4000);
    }

    const errText = await res.text();
    lastStatus = res.status;
    lastErrSnippet = errText.slice(0, 500);
    logger.error("Gemini HTTP error", { status: res.status, attempt, errText: lastErrSnippet, model });

    const retryable = res.status === 503 || res.status === 429 || res.status === 500;
    if (retryable && attempt < maxAttempts) {
      await sleepMs(600 * attempt * attempt);
      continue;
    }

    if (res.status === 503 || res.status === 429) {
      throw new HttpsError("unavailable", MSG_GEMINI_SOBRECARGA);
    }

    let detalhe = `HTTP ${res.status}`;
    try {
      const j = JSON.parse(errText) as { error?: { message?: string; status?: string } };
      const gm = j.error?.message?.trim();
      if (gm) {
        detalhe = `${detalhe} — ${gm}`;
      }
    } catch {
      if (errText.length > 0) {
        detalhe = `${detalhe} — ${errText.slice(0, 200)}`;
      }
    }
    throw new HttpsError("internal", `Gemini: ${detalhe}`.slice(0, 480));
  }

  logger.error("Gemini: loop inesperado sem retorno", { lastStatus, lastErrSnippet, model });
  throw new HttpsError(
    "internal",
    "Não foi possível obter resposta do assistente. Tente novamente em instantes.",
  );
}

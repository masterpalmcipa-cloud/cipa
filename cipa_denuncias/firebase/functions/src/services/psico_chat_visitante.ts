import type { Firestore } from "firebase-admin/firestore";
import * as admin from "firebase-admin";
import { HttpsError } from "firebase-functions/v2/https";

import { assertRateLimit, clientIpHashFromRequest } from "../security/rate_limit";
import { validarAccessTokenVisitante } from "./psico_pin_security";

export type PsicoChatAcao = "getEstado" | "listMensagens" | "enviarMensagem";

export interface PsicoChatVisitantePayload {
  acao?: PsicoChatAcao;
  sessionId?: string;
  empresaSlug?: string;
  accessToken?: string;
  texto?: string;
  canal?: string;
  limit?: number;
}

export interface PsicoMensagemPublica {
  id: string;
  texto: string;
  autor: string;
  canal?: string;
  createdAtMs: number | null;
}

function sanitizeMensagem(
  id: string,
  d: Record<string, unknown>,
): PsicoMensagemPublica | null {
  const texto = typeof d.texto === "string" ? d.texto : "";
  const autor = typeof d.autor === "string" ? d.autor : "";
  if (!texto || !autor) return null;
  const createdAt = d.createdAt as admin.firestore.Timestamp | undefined;
  const canal = typeof d.canal === "string" ? d.canal : undefined;
  return {
    id,
    texto,
    autor,
    canal,
    createdAtMs: createdAt?.toMillis() ?? null,
  };
}

async function carregarSessaoValidada(
  db: Firestore,
  sessionId: string,
  empresaSlug: string,
  accessToken: string,
): Promise<admin.firestore.DocumentSnapshot> {
  const ref = db.collection("psico_sessoes").doc(sessionId);
  const snap = await ref.get();
  if (!snap.exists) {
    throw new HttpsError("not-found", "Sessão não encontrada.");
  }
  const d = snap.data() as Record<string, unknown>;
  if (String(d.empresaSlug ?? "").trim() !== empresaSlug) {
    throw new HttpsError("permission-denied", "Canal inválido para esta conversa.");
  }
  if (!validarAccessTokenVisitante(d, accessToken)) {
    throw new HttpsError("permission-denied", "Acesso expirado. Use protocolo e PIN para entrar de novo.");
  }
  return snap;
}

export async function executarPsicoChatVisitante(
  db: Firestore,
  data: PsicoChatVisitantePayload,
  clientIp?: string,
): Promise<Record<string, unknown>> {
  const acao = data.acao;
  const sessionId = data.sessionId?.trim();
  const empresaSlug = data.empresaSlug?.trim();
  const accessToken = data.accessToken?.trim();
  if (!acao || !sessionId || !empresaSlug || !accessToken) {
    throw new HttpsError("invalid-argument", "Parâmetros incompletos.");
  }

  const snap = await carregarSessaoValidada(db, sessionId, empresaSlug, accessToken);
  const sd = snap.data() as Record<string, unknown>;
  const ipHash = clientIpHashFromRequest(clientIp);

  if (acao === "getEstado") {
    return {
      ok: true,
      sessionId,
      status: String(sd.status ?? "aberta"),
      protocolo: typeof sd.protocolo === "string" ? sd.protocolo : null,
      empresaSlug,
    };
  }

  if (acao === "listMensagens") {
    const limit = Math.min(Math.max(Number(data.limit) || 80, 1), 120);
    const qs = await db
      .collection("psico_sessoes")
      .doc(sessionId)
      .collection("mensagens")
      .orderBy("createdAt", "asc")
      .limit(limit)
      .get();
    const mensagens = qs.docs
      .map((doc) => sanitizeMensagem(doc.id, doc.data() as Record<string, unknown>))
      .filter((m): m is PsicoMensagemPublica => m != null);
    return { ok: true, mensagens };
  }

  if (acao === "enviarMensagem") {
    if (String(sd.status ?? "") === "encerrada") {
      throw new HttpsError("failed-precondition", "Esta conversa foi encerrada.");
    }
    const texto = data.texto?.trim() ?? "";
    if (!texto || texto.length > 4000) {
      throw new HttpsError("invalid-argument", "Mensagem inválida.");
    }
    const canalRaw = (data.canal ?? "humano").trim().toLowerCase();
    const canal = canalRaw === "ia" ? "ia" : "humano";

    if (canal === "ia") {
      await assertRateLimit(db, "psico_ia", `${sessionId}_${ipHash}`);
    } else {
      await assertRateLimit(db, "psico_msg", `${sessionId}_${ipHash}`);
    }

    const msgData: Record<string, unknown> = {
      texto,
      autor: "denunciante",
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    };
    if (canal === "ia") msgData.canal = "ia";

    await db.collection("psico_sessoes").doc(sessionId).collection("mensagens").add(msgData);
    await db.collection("psico_sessoes").doc(sessionId).update({
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      ultimoAcessoEm: admin.firestore.FieldValue.serverTimestamp(),
    });

    return { ok: true, canal };
  }

  throw new HttpsError("invalid-argument", "Ação inválida.");
}

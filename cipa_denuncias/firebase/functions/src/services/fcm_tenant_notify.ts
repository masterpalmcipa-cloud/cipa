import * as admin from "firebase-admin";
import type { Firestore } from "firebase-admin/firestore";

import { logger } from "../utils/logger";

/** Alinhado a `lib/core/utils/fcm_tenant_topic.dart`. */
export function fcmTopicForEmpresa(empresaId: string): string {
  const safe = String(empresaId ?? "")
    .trim()
    .replace(/[^a-zA-Z0-9\-_.~%]/g, "_");
  return `cipa_e_${safe}`;
}

/**
 * Push para todos os dispositivos admin inscritos no tópico do tenant.
 * `data` — valores só string (requisito FCM).
 */
export async function notifyTenantAdminsPush(opts: {
  empresaId: string;
  title: string;
  body: string;
  data?: Record<string, string>;
}): Promise<void> {
  const empresaId = String(opts.empresaId ?? "").trim();
  if (!empresaId) {
    return;
  }
  const topic = fcmTopicForEmpresa(empresaId);
  const data: Record<string, string> = { ...(opts.data ?? {}) };
  try {
    await admin.messaging().send({
      topic,
      notification: {
        title: opts.title.slice(0, 200),
        body: opts.body.slice(0, 400),
      },
      data,
      android: {
        priority: "high",
        notification: {
          channelId: "cipa_admin",
          defaultSound: true,
        },
      },
      apns: {
        payload: {
          aps: {
            sound: "default",
            badge: 1,
          },
        },
      },
    });
    logger.info("fcm tenant push enviado", { topic, kind: data.kind ?? "" });
  } catch (e: unknown) {
    const msg = e instanceof Error ? e.message : String(e);
    logger.warn("fcm tenant push falhou (não bloqueia)", { topic, msg });
  }
}

/** Só visitante + canal humano (igual ao filtro de e-mail). */
export async function notifyPsicoVisitanteMensagemPushIfEligible(
  db: Firestore,
  sessionId: string,
  msgId: string,
): Promise<void> {
  const msgSnap = await db
    .collection("psico_sessoes")
    .doc(sessionId)
    .collection("mensagens")
    .doc(msgId)
    .get();
  if (!msgSnap.exists) return;
  const md = msgSnap.data() as { autor?: string; texto?: string; canal?: string };
  if (String(md.autor ?? "").toLowerCase() !== "denunciante") return;
  if (String(md.canal ?? "humano").toLowerCase() === "ia") return;

  const texto = String(md.texto ?? "").trim();
  if (!texto) return;

  const sessSnap = await db.collection("psico_sessoes").doc(sessionId).get();
  if (!sessSnap.exists) return;
  const st = String((sessSnap.data() as { status?: string }).status ?? "");
  if (st === "encerrada") return;

  const empresaId = String((sessSnap.data() as { empresaId?: string }).empresaId ?? "").trim();
  if (!empresaId) return;

  const preview = texto.slice(0, 120);
  await notifyTenantAdminsPush({
    empresaId,
    title: "Nova mensagem no chat",
    body: `${preview}${preview.length >= 120 ? "…" : ""}`,
    data: { kind: "psico_msg", sessionId },
  });
}

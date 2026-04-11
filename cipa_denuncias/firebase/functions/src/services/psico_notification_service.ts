import type { Firestore } from "firebase-admin/firestore";
import type { WhatsappEnv } from "../config/env";
import { FirestoreRepository, type LogEnvioPayload } from "../repositories/firestore_repository";
import type { EmpresaDoc } from "../types/firestore_docs";
import { WhatsappApiError } from "../types/whatsapp_types";
import { logger } from "../utils/logger";
import { ensureIntegracaoJobOnce } from "../utils/integracao_job_once";
import { WhatsAppService } from "./whatsapp_service";
import { destinosWhatsappPsico } from "./denuncia_notification_service";

interface PsicoSessaoDoc {
  empresaId?: string;
  empresaSlug?: string;
  status?: string;
}

function buildMensagemNovaSessao(empresa: EmpresaDoc, empresaSlug: string, sessionId: string): string {
  const nome = (empresa.nome ?? "").trim() || "Empresa";
  return [
    "--------------------------------",
    "💬 Nova sessão — Apoio psicológico CIPA",
    "",
    `Empresa: ${nome}`,
    `Canal público: /d/${empresaSlug}`,
    `ID da sessão: ${sessionId}`,
    "Status: aberta (aguardando atendimento)",
    "",
    "Esta mensagem refere-se apenas ao atendimento psicológico, não a denúncias.",
    "--------------------------------",
  ].join("\n");
}

export class PsicoNotificationService {
  constructor(
    private readonly db: Firestore,
    private readonly repo: FirestoreRepository,
    private readonly wa: WhatsAppService,
  ) {}

  async processNovaSessao(sessionId: string): Promise<void> {
    const snap = await this.db.collection("psico_sessoes").doc(sessionId).get();
    if (!snap.exists) {
      logger.warn("psico_sessoes: documento não encontrado", { sessionId });
      return;
    }
    const data = snap.data() as PsicoSessaoDoc;
    const empresaId = String(data.empresaId ?? "").trim();
    const empresaSlug = String(data.empresaSlug ?? "").trim();
    if (!empresaId) {
      logger.warn("psico_sessoes: sem empresaId", { sessionId });
      return;
    }

    const emp = await this.repo.getEmpresa(empresaId);
    if (!emp) {
      logger.warn("psico notificação: empresa não encontrada", { empresaId, sessionId });
      return;
    }

    const empresa = emp.data;
    if (empresa.ativo === false) return;

    const destinos = destinosWhatsappPsico(empresa);
    if (destinos.length === 0) {
      logger.info("psico notificação: nenhum número configurado (whatsappNotificacaoPsico)", {
        empresaId,
        sessionId,
      });
      return;
    }

    const waJobId = `psico_wa_nova_sessao_${sessionId}`;
    if (!(await ensureIntegracaoJobOnce(this.db, waJobId, { sessionId, empresaId, tipo: "psico_wa_nova_sessao" }))) {
      logger.info("psico WA: idempotência — job já registrado", { sessionId });
      return;
    }

    const text = buildMensagemNovaSessao(empresa, empresaSlug || "—", sessionId);
    const logDenunciaId = `psico_sessao:${sessionId}`;
    const failures: string[] = [];
    let okCount = 0;

    for (let i = 0; i < destinos.length; i++) {
      const to = destinos[i]!;
      try {
        const { responseJson, messageId } = await this.wa.sendTextMessage(to, text);
        const logPayload: LogEnvioPayload = {
          denunciaId: logDenunciaId,
          empresaId,
          canal: "whatsapp",
          payload: {
            sessionId,
            tipo: "psico_nova_sessao",
            toSuffix: to.slice(-4),
            graphMessageId: messageId ?? null,
            destinoIndex: i,
            totalDestinos: destinos.length,
            origem: "automatico",
          },
          status: "sucesso",
          resposta: responseJson.slice(0, 8000),
        };
        await this.repo.createLogEnvio(logPayload);
        okCount++;
      } catch (err: unknown) {
        const { httpStatus, body, message } = this.normalizeError(err);
        failures.push(`…${to.slice(-4)}: ${message}`);
        await this.repo.createLogEnvio({
          denunciaId: logDenunciaId,
          empresaId,
          canal: "whatsapp",
          payload: {
            sessionId,
            tipo: "psico_nova_sessao",
            toSuffix: to.slice(-4),
            httpStatus,
            destinoIndex: i,
            totalDestinos: destinos.length,
            origem: "automatico",
          },
          status: "erro",
          resposta: [message, body?.slice(0, 2000)].filter(Boolean).join(" | ").slice(0, 8000),
        });
      }
    }

    if (failures.length > 0 && okCount > 0) {
      await this.repo.createLogEnvio({
        denunciaId: logDenunciaId,
        empresaId,
        canal: "whatsapp",
        payload: {
          sessionId,
          tipo: "psico_nova_sessao",
          resumo: "parcial",
          okCount,
          totalDestinos: destinos.length,
          origem: "automatico",
        },
        status: "parcial",
        resposta: `Envio parcial (${okCount}/${destinos.length}). ${failures.join("; ")}`.slice(0, 8000),
      });
    }

    if (okCount === 0 && failures.length > 0) {
      logger.error("WhatsApp psico: todos os destinos falharam", { sessionId, empresaId, failures });
    } else {
      logger.info("WhatsApp psico concluído", { sessionId, empresaId, okCount, total: destinos.length });
    }
  }

  private normalizeError(err: unknown): { httpStatus: number | null; body: string; message: string } {
    if (err instanceof WhatsappApiError) {
      return {
        httpStatus: err.httpStatus,
        body: err.body.slice(0, 8000),
        message: err.graph?.error?.message ?? err.message,
      };
    }
    if (err instanceof Error) {
      return { httpStatus: null, body: "", message: err.message };
    }
    return { httpStatus: null, body: "", message: String(err) };
  }
}

export function createPsicoNotificationService(db: Firestore, env: WhatsappEnv): PsicoNotificationService {
  const repo = new FirestoreRepository(db);
  const wa = new WhatsAppService(env);
  return new PsicoNotificationService(db, repo, wa);
}

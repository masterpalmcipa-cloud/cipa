import * as admin from "firebase-admin";
import type { WhatsappEnv } from "../config/env";
import { FirestoreRepository, type LogEnvioPayload } from "../repositories/firestore_repository";
import type { DenunciaDoc, EmpresaDoc } from "../types/firestore_docs";
import { WhatsappApiError } from "../types/whatsapp_types";
import { logger } from "../utils/logger";
import { WhatsAppService } from "./whatsapp_service";

const SEP = "--------------------------------";

const LABEL_CATEGORIA: Record<string, string> = {
  assedio: "Assédio",
  seguranca: "Segurança",
  acidente: "Acidente",
  epi: "EPI",
  conduta: "Conduta",
  outro: "Outro",
};

const LABEL_PRIORIDADE: Record<string, string> = {
  baixa: "Baixa",
  media: "Média",
  alta: "Alta",
};

/** Alinhado ao `StatusDenuncia.labelPt` do app Flutter. */
const LABEL_STATUS: Record<string, string> = {
  recebida: "Recebida",
  triagem: "Triagem",
  em_analise: "Em análise",
  em_investigacao: "Em investigação",
  aguardando_decisao: "Aguardando decisão",
  concluida: "Concluída",
  resolvida: "Resolvida",
  arquivada: "Arquivada",
};

function statusLabelPt(denuncia: DenunciaDoc): string {
  const raw = String(denuncia.status ?? "")
    .trim()
    .toLowerCase();
  if (!raw) return "Recebida";
  const fallback = String(denuncia.status ?? "").trim() || "Recebida";
  return LABEL_STATUS[raw] ?? fallback;
}

function formatDatePtBr(createdAt: DenunciaDoc["createdAt"]): string {
  if (!createdAt?.toDate) return new Date().toISOString();
  try {
    return createdAt.toDate().toLocaleString("pt-BR", { timeZone: "America/Sao_Paulo" });
  } catch {
    return new Date().toISOString();
  }
}

function onlyDigits(phone: string): string {
  return String(phone ?? "").replace(/\D/g, "");
}

const MAX_DESTINOS_DENUNCIA = 5;
const MAX_DESTINOS_PSICO = 5;

/** Lista de destinos E.164 (só dígitos) para alerta de denúncia. */
export function destinosWhatsappDenuncia(empresa: EmpresaDoc): string[] {
  const raw = empresa.whatsappNotificacaoDenuncias;
  const arr = Array.isArray(raw) ? raw : [];
  const out: string[] = [];
  for (const x of arr) {
    const d = onlyDigits(String(x));
    if (d.length >= 10) out.push(d);
    if (out.length >= MAX_DESTINOS_DENUNCIA) break;
  }
  if (out.length > 0) return out;
  const fallback = onlyDigits(empresa.whatsapp ?? "");
  return fallback.length >= 10 ? [fallback] : [];
}

/** Só apoio psicológico — não usa o fallback do WhatsApp corporativo. */
export function destinosWhatsappPsico(empresa: EmpresaDoc): string[] {
  const raw = empresa.whatsappNotificacaoPsico;
  const arr = Array.isArray(raw) ? raw : [];
  const out: string[] = [];
  for (const x of arr) {
    const d = onlyDigits(String(x));
    if (d.length >= 10) out.push(d);
    if (out.length >= MAX_DESTINOS_PSICO) break;
  }
  return out;
}

function buildIdentificacao(d: DenunciaDoc): string {
  const tipo = (d.tipo ?? "").toLowerCase();
  if (tipo === "anonima") return "Anônima";
  const nome = (d.nome ?? "").trim();
  const tel = (d.telefone ?? "").trim();
  if (!nome && !tel) return "Identificada (dados não informados)";
  return [nome, tel].filter(Boolean).join(" · ");
}

/**
 * Monta o texto do alerta (template da empresa ou layout padrão CIPA).
 */
export function buildAlertMessage(empresa: EmpresaDoc, denuncia: DenunciaDoc): string {
  const tpl = (empresa.templateWhatsappAlerta ?? "").trim();
  const protocolo = denuncia.protocolo ?? "";
  const nomeEmpresa = empresa.nome ?? "";
  const tipoLabel =
    (denuncia.tipo ?? "").toLowerCase() === "identificada" ? "Identificada" : "Anônima";
  const cat = LABEL_CATEGORIA[denuncia.categoria ?? ""] ?? denuncia.categoria ?? "";
  const pri = LABEL_PRIORIDADE[denuncia.prioridade ?? ""] ?? denuncia.prioridade ?? "";
  const local = (denuncia.local ?? "").trim() || "—";
  const dataStr = formatDatePtBr(denuncia.createdAt);
  const ident = buildIdentificacao(denuncia);
  const mensagem = (denuncia.mensagem ?? "").trim() || "—";
  const statusPt = statusLabelPt(denuncia);

  if (tpl) {
    return tpl
      .replaceAll("{{protocolo}}", protocolo)
      .replaceAll("{{empresa}}", nomeEmpresa)
      .replaceAll("{{categoria}}", cat)
      .replaceAll("{{prioridade}}", pri)
      .replaceAll("{{tipo}}", tipoLabel)
      .replaceAll("{{status}}", statusPt)
      .replaceAll("{{local}}", local)
      .replaceAll("{{data}}", dataStr)
      .replaceAll("{{identificacao}}", ident)
      .replaceAll("{{mensagem}}", mensagem);
  }

  return [
    SEP,
    "⚠️ Nova denúncia recebida - CIPA",
    "",
    `Protocolo: ${protocolo}`,
    `Empresa: ${nomeEmpresa}`,
    `Tipo: ${tipoLabel}`,
    `Categoria: ${cat}`,
    `Prioridade: ${pri}`,
    `Local/Setor: ${local}`,
    `Data: ${dataStr}`,
    "",
    `Denunciante: ${ident}`,
    "",
    "Mensagem:",
    mensagem,
    SEP,
  ].join("\n");
}

export interface ProcessOptions {
  /** Ignora idempotência e reenvia (ex.: correção manual). */
  force?: boolean;
}

export class DenunciaNotificationService {
  constructor(
    private readonly repo: FirestoreRepository,
    private readonly wa: WhatsAppService,
  ) {}

  /**
   * Fluxo completo: validação, idempotência, envio, persistência e log.
   */
  async processDenunciaNotification(denunciaId: string, options: ProcessOptions = {}): Promise<void> {
    const snap = await this.repo.getDenuncia(denunciaId);
    if (!snap) {
      logger.warn("Denúncia não encontrada", { denunciaId });
      return;
    }

    const denuncia = snap.data;
    const empresaId = denuncia.empresaId?.trim();
    if (!empresaId) {
      await this.persistErro(denunciaId, "—", "Denúncia sem empresaId.", null);
      return;
    }

    if (!options.force) {
      if (denuncia.notificacaoWhatsappStatus === "enviado") {
        logger.info("Idempotência: status já enviado", { denunciaId });
        return;
      }
    }

    const emp = await this.repo.getEmpresa(empresaId);
    if (!emp) {
      await this.persistErro(denunciaId, empresaId, "Empresa não encontrada.", null);
      return;
    }

    const empresa = emp.data;
    if (empresa.ativo === false) {
      await this.persistErro(denunciaId, empresaId, "Empresa inativa.", null);
      return;
    }

    const destinos = destinosWhatsappDenuncia(empresa);
    if (destinos.length === 0) {
      await this.persistErro(
        denunciaId,
        empresaId,
        "Nenhum número WhatsApp válido para denúncia. Configure em Configuração ou o WhatsApp corporativo.",
        null,
      );
      return;
    }

    const text = buildAlertMessage(empresa, denuncia);
    const failures: string[] = [];
    let okCount = 0;

    for (let i = 0; i < destinos.length; i++) {
      const to = destinos[i]!;
      try {
        const { responseJson, messageId } = await this.wa.sendTextMessage(to, text);
        const logPayload: LogEnvioPayload = {
          denunciaId,
          empresaId,
          canal: "whatsapp",
          payload: {
            toSuffix: to.slice(-4),
            graphMessageId: messageId ?? null,
            bytesApprox: text.length,
            destinoIndex: i,
            totalDestinos: destinos.length,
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
          denunciaId,
          empresaId,
          canal: "whatsapp",
          payload: { toSuffix: to.slice(-4), httpStatus, destinoIndex: i },
          status: "erro",
          resposta: [message, body?.slice(0, 2000)].filter(Boolean).join(" | ").slice(0, 8000),
        });
      }
    }

    if (failures.length === 0) {
      await this.repo.updateDenunciaNotificationStatus(denunciaId, {
        status: "enviado",
        erro: null,
        enviadoEm: admin.firestore.Timestamp.now(),
      });
      logger.info("Notificação WhatsApp enviada", {
        denunciaId,
        empresaId,
        destinos: destinos.length,
      });
    } else if (okCount === 0) {
      await this.persistErro(denunciaId, empresaId, failures.join("; "), null);
    } else {
      await this.repo.updateDenunciaNotificationStatus(denunciaId, {
        status: "erro",
        erro: `Envio parcial (${okCount}/${destinos.length}). ${failures.join("; ")}`.slice(0, 1000),
        enviadoEm: admin.firestore.Timestamp.now(),
      });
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

  private async persistErro(
    denunciaId: string,
    empresaId: string,
    message: string,
    httpStatus: number | null,
    rawBody?: string | null,
  ): Promise<void> {
    const resposta = [
      message,
      httpStatus != null ? `HTTP ${httpStatus}` : "",
      rawBody ? rawBody.slice(0, 4000) : "",
    ]
      .filter(Boolean)
      .join(" | ");

    await this.repo.createLogEnvio({
      denunciaId,
      empresaId: empresaId || "—",
      canal: "whatsapp",
      payload: { httpStatus },
      status: "erro",
      resposta: resposta.slice(0, 8000),
    });

    await this.repo.updateDenunciaNotificationStatus(denunciaId, {
      status: "erro",
      erro: message.slice(0, 1000),
      enviadoEm: null,
    });

    logger.error("Falha na notificação WhatsApp", { denunciaId, empresaId, message });
  }
}

/** Factory para uso nos handlers. */
export function createDenunciaNotificationService(
  db: admin.firestore.Firestore,
  env: WhatsappEnv,
): DenunciaNotificationService {
  const repo = new FirestoreRepository(db);
  const wa = new WhatsAppService(env);
  return new DenunciaNotificationService(repo, wa);
}

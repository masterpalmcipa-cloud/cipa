import type { Timestamp } from "firebase-admin/firestore";

/** Campos relevantes do documento `denuncias/{id}` (espelho flexível do app Flutter). */
export interface DenunciaDoc {
  empresaId?: string;
  empresaSlug?: string;
  protocolo?: string;
  tipo?: string;
  nome?: string | null;
  telefone?: string | null;
  email?: string | null;
  categoria?: string;
  prioridade?: string;
  local?: string | null;
  mensagem?: string;
  /** Ausente, null ou string vazia = ainda sem anexo registrado no Firestore. */
  imagemUrl?: string | null;
  notificacaoWhatsappStatus?: string;
  notificacaoWhatsappErro?: string | null;
  notificacaoWhatsappEnviadoEm?: Timestamp | null;
  notificacaoEmailStatus?: string;
  notificacaoEmailErro?: string | null;
  notificacaoEmailEnviadoEm?: Timestamp | null;
  createdAt?: Timestamp | null;
  /** Ex.: recebida, em_analise — usado em template WhatsApp (`{{status}}`). */
  status?: string;
}

/** Campos relevantes de `empresas/{id}`. */
export interface EmpresaDoc {
  nome?: string;
  slug?: string;
  whatsapp?: string;
  /** Até 5 números (E.164); se vazio, usa `whatsapp` para alertas de denúncia. */
  whatsappNotificacaoDenuncias?: string[];
  /** Até 5 números só para notificações de apoio psicológico (nova sessão). */
  whatsappNotificacaoPsico?: string[];
  /** Até 5 e-mails para alerta de denúncia (SMTP nas Functions). */
  emailsNotificacaoDenuncias?: string[];
  /** Até 3 e-mails para apoio psicológico (sessão + mensagens chat humano). */
  emailsNotificacaoPsico?: string[];
  /** URL base opcional para links nos e-mails (sobrescreve segredo `PUBLIC_APP_BASE_URL`). */
  publicBaseUrlForEmails?: string | null;
  ativo?: boolean;
  templateWhatsappAlerta?: string | null;
  /** Horas úteis indicativas para resposta humana (boas-vindas automáticas). */
  psicoPrazoRespostaHoras?: number | null;
  /** Texto customizado de boas-vindas; se vazio, o backend monta o padrão. */
  psicoTextoBoasVindas?: string | null;
  /** Habilita aba “Apoio com IA” no chat público (requer GEMINI_API_KEY nas Functions). */
  psicoIaHabilitado?: boolean;
  /** Prompt de sistema (instruções) — se vazio, o backend usa o texto padrão. */
  psicoIaPromptSistema?: string | null;
  /** Ex.: gemini-2.5-flash — se vazio, usa o modelo padrão do backend. */
  psicoIaModelo?: string | null;
  /** 0–2; se ausente ou inválido, usa 0,65. */
  psicoIaTemperatura?: number | null;
}

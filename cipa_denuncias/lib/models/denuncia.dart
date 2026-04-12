import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/date_utils.dart';
import 'enums.dart';
import 'participante_comite.dart';

class Denuncia {
  const Denuncia({
    required this.id,
    required this.empresaId,
    required this.empresaSlug,
    required this.protocolo,
    required this.tipo,
    this.nome,
    this.telefone,
    this.email,
    required this.categoria,
    required this.prioridade,
    this.local,
    required this.mensagem,
    this.imagemUrl,
    required this.status,
    this.observacaoInterna,
    required this.origemQr,
    required this.notificacaoWhatsappStatus,
    this.notificacaoWhatsappErro,
    this.notificacaoWhatsappEnviadoEm,
    this.notificacaoEmailStatus,
    this.notificacaoEmailErro,
    this.notificacaoEmailEnviadoEm,
    this.createdAt,
    this.updatedAt,
    this.pinSalt,
    this.pinHash,
    this.resumoPublico,
    this.unidadeId,
    this.unidadeNome,
    this.emailContatoOpcional,
    this.consentimentoResumo,
    this.consentimentoAceitoEm,
    this.responsavelAtribuicao,
    this.complianceRisco,
    this.decisaoFinal,
    this.motivoEncerramento,
    this.etapasStatusEm,
    this.parecerFinal,
    this.tipoDecisaoColegiado,
    this.decisaoEm,
    this.decididoPor,
    this.decididoPorNome,
    this.participantesComite = const [],
  });

  final String id;
  final String empresaId;
  final String empresaSlug;
  final String protocolo;
  final TipoDenuncia tipo;
  final String? nome;
  final String? telefone;
  final String? email;
  final CategoriaDenuncia categoria;
  final PrioridadeDenuncia prioridade;
  final String? local;
  final String mensagem;
  final String? imagemUrl;
  final StatusDenuncia status;
  final String? observacaoInterna;
  final String origemQr;
  final String notificacaoWhatsappStatus;
  final String? notificacaoWhatsappErro;
  final DateTime? notificacaoWhatsappEnviadoEm;
  final String? notificacaoEmailStatus;
  final String? notificacaoEmailErro;
  final DateTime? notificacaoEmailEnviadoEm;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  /// Salt para PIN de acompanhamento (não é segredo; o hash do PIN é o que protege).
  final String? pinSalt;
  /// SHA-256 hex de `pin + pinSalt` (PIN nunca armazenado em texto puro).
  final String? pinHash;
  /// Texto opcional exibido no acompanhamento público (preenchível pelo admin no futuro).
  final String? resumoPublico;
  final String? unidadeId;
  final String? unidadeNome;
  /// E-mail opcional para retorno (ex.: denúncia anônima), sem obrigatoriedade.
  final String? emailContatoOpcional;
  /// Snapshot mínimo do texto de consentimento aceito (LGPD).
  final String? consentimentoResumo;
  final DateTime? consentimentoAceitoEm;

  /// Responsável pelo caso (texto livre; histórico de mudanças em [DenunciaHistorico]).
  final String? responsavelAtribuicao;

  /// Risco de compliance: `baixa` | `media` | `alta` | `critica`.
  final String? complianceRisco;

  /// Complemento textual da decisão (interno); legado pode conter texto misto antes do P1b.
  final String? decisaoFinal;

  /// Motivo de arquivamento ou conclusão (interno).
  final String? motivoEncerramento;

  /// Timestamps da primeira entrada em cada status (chave = [StatusDenuncia.firestoreValue]).
  final Map<String, DateTime>? etapasStatusEm;

  /// Parecer / análise descritiva (P1b), separado de [decisaoFinal] e do tipo objetivo.
  final String? parecerFinal;

  /// Classificação objetiva da decisão colegiada (Firestore: string estável).
  final String? tipoDecisaoColegiado;

  /// Participantes autorizados no caso (snapshot uid + nome).
  final List<ParticipanteComiteRef> participantesComite;

  /// Momento em que a decisão foi formalizada (última gravação relevante).
  final DateTime? decisaoEm;

  /// UID de quem formalizou a última decisão registrada.
  final String? decididoPor;

  /// Nome exibível (snapshot) de [decididoPor].
  final String? decididoPorNome;

  factory Denuncia.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return Denuncia(
      id: doc.id,
      empresaId: d['empresaId'] as String? ?? '',
      empresaSlug: d['empresaSlug'] as String? ?? '',
      protocolo: d['protocolo'] as String? ?? '',
      tipo: TipoDenuncia.fromString(d['tipo'] as String?) ?? TipoDenuncia.anonima,
      nome: d['nome'] as String?,
      telefone: d['telefone'] as String?,
      email: d['email'] as String?,
      categoria: CategoriaDenuncia.fromString(d['categoria'] as String?) ?? CategoriaDenuncia.outro,
      prioridade: PrioridadeDenuncia.fromString(d['prioridade'] as String?) ?? PrioridadeDenuncia.media,
      local: d['local'] as String?,
      mensagem: d['mensagem'] as String? ?? '',
      imagemUrl: d['imagemUrl'] as String?,
      status: StatusDenuncia.fromString(d['status'] as String?) ?? StatusDenuncia.recebida,
      observacaoInterna: d['observacaoInterna'] as String?,
      origemQr: d['origemQr'] as String? ?? 'qr',
      notificacaoWhatsappStatus: d['notificacaoWhatsappStatus'] as String? ?? 'pendente',
      notificacaoWhatsappErro: d['notificacaoWhatsappErro'] as String?,
      notificacaoWhatsappEnviadoEm: timestampToDateTime(d['notificacaoWhatsappEnviadoEm']),
      notificacaoEmailStatus: d['notificacaoEmailStatus'] as String?,
      notificacaoEmailErro: d['notificacaoEmailErro'] as String?,
      notificacaoEmailEnviadoEm: timestampToDateTime(d['notificacaoEmailEnviadoEm']),
      createdAt: timestampToDateTime(d['createdAt']),
      updatedAt: timestampToDateTime(d['updatedAt']),
      pinSalt: d['pinSalt'] as String?,
      pinHash: d['pinHash'] as String?,
      resumoPublico: d['resumoPublico'] as String?,
      unidadeId: d['unidadeId'] as String?,
      unidadeNome: d['unidadeNome'] as String?,
      emailContatoOpcional: d['emailContatoOpcional'] as String?,
      consentimentoResumo: d['consentimentoResumo'] as String?,
      consentimentoAceitoEm: timestampToDateTime(d['consentimentoAceitoEm']),
      responsavelAtribuicao: d['responsavelAtribuicao'] as String?,
      complianceRisco: d['complianceRisco'] as String?,
      decisaoFinal: d['decisaoFinal'] as String?,
      motivoEncerramento: d['motivoEncerramento'] as String?,
      etapasStatusEm: _parseEtapasStatusEm(d['etapasStatusEm']),
      parecerFinal: d['parecerFinal'] as String?,
      tipoDecisaoColegiado: d['tipoDecisaoColegiado'] as String?,
      participantesComite: _parseParticipantesComite(d['participantesComite']),
      decisaoEm: timestampToDateTime(d['decisaoEm']),
      decididoPor: d['decididoPor'] as String?,
      decididoPorNome: d['decididoPorNome'] as String?,
    );
  }

  static List<ParticipanteComiteRef> _parseParticipantesComite(dynamic raw) {
    if (raw is! List) return const [];
    final out = <ParticipanteComiteRef>[];
    for (final e in raw) {
      final p = ParticipanteComiteRef.tryParse(e);
      if (p != null) out.add(p);
    }
    return out;
  }

  static Map<String, DateTime>? _parseEtapasStatusEm(dynamic raw) {
    if (raw is! Map) return null;
    final out = <String, DateTime>{};
    raw.forEach((k, v) {
      final t = timestampToDateTime(v);
      if (t != null) out[k.toString()] = t;
    });
    return out.isEmpty ? null : out;
  }

  Map<String, dynamic> toCreateMap() {
    return {
      'empresaId': empresaId,
      'empresaSlug': empresaSlug,
      'protocolo': protocolo,
      'tipo': tipo.firestoreValue,
      'nome': nome,
      'telefone': telefone,
      'email': email,
      'categoria': categoria.firestoreValue,
      'prioridade': prioridade.firestoreValue,
      'local': local,
      'mensagem': mensagem,
      'imagemUrl': imagemUrl,
      'status': status.firestoreValue,
      'observacaoInterna': observacaoInterna,
      'origemQr': origemQr,
      'notificacaoWhatsappStatus': notificacaoWhatsappStatus,
      'notificacaoWhatsappErro': notificacaoWhatsappErro,
      'pinSalt': pinSalt,
      'pinHash': pinHash,
      'resumoPublico': resumoPublico,
      'unidadeId': unidadeId,
      'unidadeNome': unidadeNome,
      'emailContatoOpcional': emailContatoOpcional,
      'consentimentoResumo': consentimentoResumo,
      'consentimentoAceitoEm': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  Map<String, dynamic> toUpdateMap() {
    return {
      'status': status.firestoreValue,
      'observacaoInterna': observacaoInterna,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}

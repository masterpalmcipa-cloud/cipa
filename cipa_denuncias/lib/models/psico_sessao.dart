import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/date_utils.dart';

/// Retorno de [PsicoSessaoRepository.criarSessao] — PIN só na memória, para exibir ao usuário.
class PsicoNovaSessaoResult {
  const PsicoNovaSessaoResult({
    required this.sessionId,
    required this.protocolo,
    required this.pinAcompanhamento,
  });

  final String sessionId;
  final String protocolo;
  final String pinAcompanhamento;
}

enum PsicoSessaoStatus {
  aberta('aberta'),
  emAtendimento('em_atendimento'),
  encerrada('encerrada');

  const PsicoSessaoStatus(this.firestoreValue);
  final String firestoreValue;

  static PsicoSessaoStatus? fromString(String? v) {
    if (v == null) return null;
    for (final e in PsicoSessaoStatus.values) {
      if (e.firestoreValue == v) return e;
    }
    return null;
  }

  String get labelPt {
    switch (this) {
      case PsicoSessaoStatus.aberta:
        return 'Aberta';
      case PsicoSessaoStatus.emAtendimento:
        return 'Em atendimento';
      case PsicoSessaoStatus.encerrada:
        return 'Encerrada';
    }
  }
}

class PsicoSessao {
  const PsicoSessao({
    required this.id,
    required this.empresaId,
    required this.empresaSlug,
    required this.status,
    this.denunciaId,
    this.protocolo,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String empresaId;
  final String empresaSlug;
  final PsicoSessaoStatus status;
  final String? denunciaId;
  /// Protocolo para retorno à conversa (com PIN), quando existir.
  final String? protocolo;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory PsicoSessao.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return PsicoSessao(
      id: doc.id,
      empresaId: d['empresaId'] as String? ?? '',
      empresaSlug: d['empresaSlug'] as String? ?? '',
      status: PsicoSessaoStatus.fromString(d['status'] as String?) ?? PsicoSessaoStatus.aberta,
      denunciaId: d['denunciaId'] as String?,
      protocolo: d['protocolo'] as String?,
      createdAt: timestampToDateTime(d['createdAt']),
      updatedAt: timestampToDateTime(d['updatedAt']),
    );
  }
}

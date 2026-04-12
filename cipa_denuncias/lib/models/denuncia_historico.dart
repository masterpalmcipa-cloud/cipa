import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/date_utils.dart';

/// Tipos de evento no histórico **oficial** (diferente de notas internas livres).
enum HistoricoDenunciaTipo {
  mudancaStatus('mudanca_status'),
  andamento('andamento'),
  mudancaPrioridade('mudanca_prioridade'),
  mudancaGovernanca('mudanca_governanca');

  const HistoricoDenunciaTipo(this.firestoreValue);
  final String firestoreValue;

  static HistoricoDenunciaTipo fromString(String? v) {
    if (v == null) return HistoricoDenunciaTipo.mudancaStatus;
    for (final e in HistoricoDenunciaTipo.values) {
      if (e.firestoreValue == v) return e;
    }
    return HistoricoDenunciaTipo.mudancaStatus;
  }
}

class DenunciaHistorico {
  const DenunciaHistorico({
    required this.id,
    required this.denunciaId,
    this.statusAnterior,
    required this.novoStatus,
    this.observacao,
    required this.alteradoPor,
    this.createdAt,
    this.tipoEvento = HistoricoDenunciaTipo.mudancaStatus,
    this.prioridadeAnterior,
    this.prioridadeNova,
  });

  final String id;
  final String denunciaId;
  final String? statusAnterior;
  final String novoStatus;
  final String? observacao;
  final String alteradoPor;
  final DateTime? createdAt;
  final HistoricoDenunciaTipo tipoEvento;
  final String? prioridadeAnterior;
  final String? prioridadeNova;

  factory DenunciaHistorico.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return DenunciaHistorico(
      id: doc.id,
      denunciaId: d['denunciaId'] as String? ?? '',
      statusAnterior: d['statusAnterior'] as String?,
      novoStatus: d['novoStatus'] as String? ?? '',
      observacao: d['observacao'] as String?,
      alteradoPor: d['alteradoPor'] as String? ?? '',
      createdAt: timestampToDateTime(d['createdAt']),
      tipoEvento: HistoricoDenunciaTipo.fromString(d['tipoEvento'] as String?),
      prioridadeAnterior: d['prioridadeAnterior'] as String?,
      prioridadeNova: d['prioridadeNova'] as String?,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'denunciaId': denunciaId,
      'statusAnterior': statusAnterior,
      'novoStatus': novoStatus,
      'observacao': observacao,
      'alteradoPor': alteradoPor,
      'tipoEvento': tipoEvento.firestoreValue,
      'prioridadeAnterior': prioridadeAnterior,
      'prioridadeNova': prioridadeNova,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}

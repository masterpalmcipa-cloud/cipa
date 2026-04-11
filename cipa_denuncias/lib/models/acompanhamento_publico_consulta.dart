import 'package:cloud_firestore/cloud_firestore.dart';

/// Resposta pública da consulta de acompanhamento (sem dados sensíveis).
class AcompanhamentoPublicoConsulta {
  const AcompanhamentoPublicoConsulta({
    required this.protocolo,
    required this.statusFirestore,
    this.updatedAt,
    this.resumoPublico,
  });

  final String protocolo;
  final String statusFirestore;
  final DateTime? updatedAt;
  final String? resumoPublico;

  factory AcompanhamentoPublicoConsulta.fromCallableMap(Map<Object?, Object?> raw) {
    final m = <String, dynamic>{};
    for (final e in raw.entries) {
      m[e.key.toString()] = e.value;
    }
    final protocolo = m['protocolo'] as String? ?? '';
    final status = m['status'] as String? ?? '';
    DateTime? updatedAt;
    final u = m['updatedAt'];
    if (u is String) {
      updatedAt = DateTime.tryParse(u);
    } else if (u is Timestamp) {
      updatedAt = u.toDate();
    } else if (u is int) {
      updatedAt = DateTime.fromMillisecondsSinceEpoch(u);
    }
    final resumo = m['resumoPublico'] as String?;
    return AcompanhamentoPublicoConsulta(
      protocolo: protocolo,
      statusFirestore: status,
      updatedAt: updatedAt,
      resumoPublico: (resumo == null || resumo.isEmpty) ? null : resumo,
    );
  }
}

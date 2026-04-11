import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/date_utils.dart';

class LogEnvio {
  const LogEnvio({
    required this.id,
    required this.denunciaId,
    this.empresaId,
    required this.canal,
    this.payload,
    required this.status,
    this.resposta,
    this.createdAt,
  });

  final String id;
  final String denunciaId;
  final String? empresaId;
  final String canal;
  final Map<String, dynamic>? payload;
  final String status;
  final String? resposta;
  final DateTime? createdAt;

  factory LogEnvio.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return LogEnvio(
      id: doc.id,
      denunciaId: d['denunciaId'] as String? ?? '',
      empresaId: d['empresaId'] as String?,
      canal: d['canal'] as String? ?? '',
      payload: d['payload'] != null ? Map<String, dynamic>.from(d['payload'] as Map) : null,
      status: d['status'] as String? ?? '',
      resposta: d['resposta'] as String?,
      createdAt: timestampToDateTime(d['createdAt']),
    );
  }
}

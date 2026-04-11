import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/date_utils.dart';

class DenunciaNotaInterna {
  const DenunciaNotaInterna({
    required this.id,
    required this.denunciaId,
    required this.empresaId,
    required this.texto,
    required this.autorUid,
    this.autorNome,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String denunciaId;
  final String empresaId;
  final String texto;
  final String autorUid;
  final String? autorNome;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory DenunciaNotaInterna.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return DenunciaNotaInterna(
      id: doc.id,
      denunciaId: d['denunciaId'] as String? ?? '',
      empresaId: d['empresaId'] as String? ?? '',
      texto: d['texto'] as String? ?? '',
      autorUid: d['autorUid'] as String? ?? '',
      autorNome: d['autorNome'] as String?,
      createdAt: timestampToDateTime(d['createdAt']),
      updatedAt: timestampToDateTime(d['updatedAt']),
    );
  }

  Map<String, dynamic> toCreateMap() {
    return {
      'denunciaId': denunciaId,
      'empresaId': empresaId,
      'texto': texto,
      'autorUid': autorUid,
      'autorNome': autorNome,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  Map<String, dynamic> toUpdateMap() {
    return {
      'texto': texto,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}

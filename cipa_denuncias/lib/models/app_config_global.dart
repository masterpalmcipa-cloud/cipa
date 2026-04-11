import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/date_utils.dart';

/// Configurações globais do produto (documento `config/app`), editáveis pelo dono.
class AppConfigGlobal {
  const AppConfigGlobal({
    this.textoAjudaPlanos = '',
    this.emailSuporte = '',
    this.observacoesDono = '',
    this.updatedAt,
  });

  final String textoAjudaPlanos;
  final String emailSuporte;
  final String observacoesDono;
  final DateTime? updatedAt;

  factory AppConfigGlobal.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return AppConfigGlobal(
      textoAjudaPlanos: d['textoAjudaPlanos'] as String? ?? '',
      emailSuporte: d['emailSuporte'] as String? ?? '',
      observacoesDono: d['observacoesDono'] as String? ?? '',
      updatedAt: timestampToDateTime(d['updatedAt']),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'textoAjudaPlanos': textoAjudaPlanos,
      'emailSuporte': emailSuporte,
      'observacoesDono': observacoesDono,
    };
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/date_utils.dart';

/// `tenant_mp_public/{empresaId}` — sem segredos.
class TenantMpPublicConfig {
  const TenantMpPublicConfig({
    required this.empresaId,
    this.publicKey,
    this.ambiente = 'producao',
    this.integracaoNome,
    this.updatedAt,
  });

  final String empresaId;
  final String? publicKey;
  final String ambiente;
  final String? integracaoNome;
  final DateTime? updatedAt;

  bool get configuracaoMinima => (publicKey ?? '').trim().length >= 8;

  factory TenantMpPublicConfig.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return TenantMpPublicConfig(
      empresaId: doc.id,
      publicKey: d['publicKey'] as String?,
      ambiente: (d['ambiente'] as String?)?.trim().toLowerCase() ?? 'producao',
      integracaoNome: d['integracaoNome'] as String?,
      updatedAt: timestampToDateTime(d['updatedAt']),
    );
  }
}

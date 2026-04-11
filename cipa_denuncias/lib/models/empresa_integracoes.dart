import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/date_utils.dart';

/// Configuração sensível por tenant — coleção `empresa_integracoes/{empresaId}`.
/// Não é lida pelo canal público (regras só admin).
class EmpresaIntegracoes {
  const EmpresaIntegracoes({
    required this.empresaId,
    this.emailsCriticos = const [],
    this.palavrasChaveCriticas = const [],
    this.emailCriticoAtivo = false,
    this.webhookAtivo = false,
    this.webhookUrl,
    this.webhookSecret,
    this.webhookEventos = const ['denuncia_criada', 'status_alterado'],
    this.updatedAt,
  });

  final String empresaId;
  final List<String> emailsCriticos;
  final List<String> palavrasChaveCriticas;
  final bool emailCriticoAtivo;
  final bool webhookAtivo;
  final String? webhookUrl;
  /// Segredo para assinatura HMAC (somente backend / painel admin autenticado).
  final String? webhookSecret;
  final List<String> webhookEventos;
  final DateTime? updatedAt;

  factory EmpresaIntegracoes.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return EmpresaIntegracoes(
      empresaId: doc.id,
      emailsCriticos: _parseList(d['emailsCriticos']),
      palavrasChaveCriticas: _parseListLower(d['palavrasChaveCriticas']),
      emailCriticoAtivo: d['emailCriticoAtivo'] as bool? ?? false,
      webhookAtivo: d['webhookAtivo'] as bool? ?? false,
      webhookUrl: d['webhookUrl'] as String?,
      webhookSecret: d['webhookSecret'] as String?,
      webhookEventos: _parseList(d['webhookEventos']),
      updatedAt: timestampToDateTime(d['updatedAt']),
    );
  }

  static List<String> _parseList(dynamic raw) {
    if (raw is! List) return [];
    return raw.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList();
  }

  static List<String> _parseListLower(dynamic raw) {
    return _parseList(raw).map((s) => s.toLowerCase()).toList();
  }

  Map<String, dynamic> toWriteMap() {
    return {
      'emailsCriticos': emailsCriticos,
      'palavrasChaveCriticas': palavrasChaveCriticas,
      'emailCriticoAtivo': emailCriticoAtivo,
      'webhookAtivo': webhookAtivo,
      'webhookUrl': webhookUrl,
      'webhookSecret': webhookSecret,
      'webhookEventos': webhookEventos,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}

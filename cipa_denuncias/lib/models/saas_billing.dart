import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/date_utils.dart';

/// Cobrança SaaS MasterPalm no documento `empresas/{id}` — campo `saasBilling`.
/// Separado do Mercado Pago operacional do tenant.
class SaasBilling {
  const SaasBilling({
    this.planoContrato,
    this.assinaturaStatus,
    this.trialInicio,
    this.trialFim,
    this.assinaturaExpiraEm,
    this.filiaisSlotsPagos = 0,
    this.ownerUserId,
    this.updatedAt,
    this.onboardingPlanoPendente = false,
    this.renovacaoCancelada = false,
    this.primeiroPagamentoProBonusAplicado = false,
    this.garantiaReembolsoAte,
    this.garantiaReembolsoEfetuado = false,
  });

  final String? planoContrato;
  final String? assinaturaStatus;
  final DateTime? trialInicio;
  final DateTime? trialFim;
  final DateTime? assinaturaExpiraEm;
  final int filiaisSlotsPagos;
  final String? ownerUserId;
  final DateTime? updatedAt;

  /// Primeiro login após cadastro: usuário ainda não escolheu plano.
  final bool onboardingPlanoPendente;

  /// Usuário pediu cancelamento da renovação; acesso até [assinaturaExpiraEm].
  final bool renovacaoCancelada;

  /// Bônus de 7 dias no primeiro pagamento de plano pago (servidor).
  final bool primeiroPagamentoProBonusAplicado;

  /// Fim da janela de garantia (reembolso integral do 1º Pro) — definido no webhook de pagamento.
  final DateTime? garantiaReembolsoAte;

  /// Reembolso pela garantia já processado (Mercado Pago).
  final bool garantiaReembolsoEfetuado;

  static SaasBilling? fromMap(dynamic raw) {
    if (raw is! Map) return null;
    final m = raw.map((k, v) => MapEntry(k.toString(), v));
    return SaasBilling(
      planoContrato: m['planoContrato'] as String?,
      assinaturaStatus: m['assinaturaStatus'] as String?,
      trialInicio: timestampToDateTime(m['trialInicio']),
      trialFim: timestampToDateTime(m['trialFim']),
      assinaturaExpiraEm: timestampToDateTime(m['assinaturaExpiraEm']),
      filiaisSlotsPagos: (m['filiaisSlotsPagos'] as num?)?.toInt() ?? 0,
      ownerUserId: m['ownerUserId'] as String?,
      updatedAt: timestampToDateTime(m['updatedAt']),
      onboardingPlanoPendente: m['onboardingPlanoPendente'] as bool? ?? false,
      renovacaoCancelada: m['renovacaoCancelada'] as bool? ?? false,
      primeiroPagamentoProBonusAplicado: m['primeiroPagamentoProBonusAplicado'] as bool? ?? false,
      garantiaReembolsoAte: timestampToDateTime(m['garantiaReembolsoAte']),
      garantiaReembolsoEfetuado: m['garantiaReembolsoEfetuado'] as bool? ?? false,
    );
  }

  /// Mapa completo para gravar o objeto `saasBilling` no Firestore (substitui o mapa anterior).
  Map<String, dynamic> toFirestoreMap() {
    final m = <String, dynamic>{
      'filiaisSlotsPagos': filiaisSlotsPagos,
      'onboardingPlanoPendente': onboardingPlanoPendente,
      'renovacaoCancelada': renovacaoCancelada,
      'primeiroPagamentoProBonusAplicado': primeiroPagamentoProBonusAplicado,
      'garantiaReembolsoEfetuado': garantiaReembolsoEfetuado,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (planoContrato != null) m['planoContrato'] = planoContrato;
    if (assinaturaStatus != null) m['assinaturaStatus'] = assinaturaStatus;
    if (trialInicio != null) m['trialInicio'] = Timestamp.fromDate(trialInicio!);
    if (trialFim != null) m['trialFim'] = Timestamp.fromDate(trialFim!);
    if (assinaturaExpiraEm != null) m['assinaturaExpiraEm'] = Timestamp.fromDate(assinaturaExpiraEm!);
    if (ownerUserId != null) m['ownerUserId'] = ownerUserId;
    if (garantiaReembolsoAte != null) m['garantiaReembolsoAte'] = Timestamp.fromDate(garantiaReembolsoAte!);
    return m;
  }
}

import 'package:cloud_functions/cloud_functions.dart';

import '../core/errors/app_exception.dart';

/// Callables SaaS — assinatura MasterPalm (Mercado Pago da plataforma).
class SaasBillingService {
  SaasBillingService(this._functions);

  final FirebaseFunctions _functions;

  Future<void> espelharBillingLegado() async {
    try {
      await _functions.httpsCallable('espelharSaasBillingLegado').call();
    } catch (e) {
      // Não bloqueia o app se falhar (rede, função antiga ainda não deployada).
    }
  }

  /// Retorna URL do Checkout Pro Mercado Pago.
  /// Para [tipo] `filial_extra`, informe [unidadeId] da filial em `pendente_pagamento`.
  /// Primeiro acesso: confirma escolha de plano após cadastro (free ou redireciona ao MP).
  Future<Map<String, dynamic>> concluirOnboardingPlano({required String escolha}) async {
    try {
      final res = await _functions.httpsCallable('concluirOnboardingPlanoSaas').call<Map<String, dynamic>>({
        'escolha': escolha.trim().toLowerCase(),
      });
      return Map<String, dynamic>.from(res.data as Map? ?? {});
    } on FirebaseFunctionsException catch (e) {
      throw AppException(e.message ?? 'Não foi possível salvar a escolha do plano.');
    }
  }

  /// Cancela renovação futura; acesso até a data de fim da vigência atual.
  /// Dentro da garantia de 7 dias (1º Pro), solicita reembolso integral no Mercado Pago.
  Future<Map<String, dynamic>> cancelarRenovacaoAssinatura() async {
    try {
      final res = await _functions.httpsCallable('cancelarRenovacaoSaas').call();
      return Map<String, dynamic>.from(res.data as Map? ?? {});
    } on FirebaseFunctionsException catch (e) {
      throw AppException(e.message ?? 'Não foi possível cancelar a renovação.');
    }
  }

  /// Reprocessa pagamento no Mercado Pago (pagamento aprovado órfão).
  Future<Map<String, dynamic>> reconciliarPagamento({
    String? paymentId,
    String? cobrancaId,
  }) async {
    try {
      final res = await _functions.httpsCallable('reconciliarPagamentoSaas').call<Map<String, dynamic>>({
        if (paymentId != null && paymentId.trim().isNotEmpty) 'paymentId': paymentId.trim(),
        if (cobrancaId != null && cobrancaId.trim().isNotEmpty) 'cobrancaId': cobrancaId.trim(),
      });
      return Map<String, dynamic>.from(res.data as Map? ?? {});
    } on FirebaseFunctionsException catch (e) {
      throw AppException(e.message ?? 'Não foi possível reconciliar o pagamento.');
    }
  }

  Future<String> criarCheckout({
    required String tipo, // mensal | trimestral | anual | filial_extra
    String? appBaseUrl,
    String? unidadeId,
  }) async {
    try {
      final res = await _functions.httpsCallable('criarCheckoutSaas').call<Map<String, dynamic>>({
        'tipo': tipo,
        if (appBaseUrl != null && appBaseUrl.trim().isNotEmpty) 'appBaseUrl': appBaseUrl.trim(),
        if (unidadeId != null && unidadeId.trim().isNotEmpty) 'unidadeId': unidadeId.trim(),
      });
      final data = res.data;
      final url = data['checkoutUrl'] as String? ?? '';
      if (url.isEmpty) throw AppException('Resposta de checkout inválida.');
      return url;
    } on FirebaseFunctionsException catch (e) {
      throw AppException(e.message ?? 'Não foi possível iniciar o pagamento.');
    }
  }
}

/// Plano escolhido no cadastro do painel admin (valores iguais ao Firestore / Cloud Function).
enum PlanoContratoAdmin {
  /// Teste de 7 dias; depois é necessário assinar um plano pago.
  free('free', 'Grátis', '7 dias de teste completo', 'Teste grátis 7 dias'),

  /// Assinatura mensal — pagamento via Mercado Pago (sem período gratuito adicional).
  mensal('mensal', 'Mensal', 'Acesso após confirmação do pagamento', 'Pro Mensal'),

  /// Assinatura trimestral — pagamento via Mercado Pago (sem período gratuito adicional).
  trimestral('trimestral', 'Trimestral', 'Acesso após confirmação do pagamento', 'Pro Trimestral'),

  /// Assinatura anual — pagamento via Mercado Pago (sem período gratuito adicional).
  anual('anual', 'Anual', 'Acesso após confirmação do pagamento', 'Pro Anual');

  const PlanoContratoAdmin(this.firestoreValue, this.labelPt, this.descricaoPt, this.labelComercial);

  final String firestoreValue;
  final String labelPt;
  final String descricaoPt;
  final String labelComercial;

  static PlanoContratoAdmin? fromFirestore(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final p in PlanoContratoAdmin.values) {
      if (p.firestoreValue == raw) return p;
    }
    return null;
  }

  /// Apenas o plano free inclui os 7 dias de teste no cadastro.
  bool get temTrialGratis => this == PlanoContratoAdmin.free;
}

/// Textos comerciais para cadastro e telas de planos (valores alinhados ao SaaS).
extension PlanoContratoAdminCadastroUi on PlanoContratoAdmin {
  /// Linha de preço para exibição; `null` no plano gratuito.
  String? get precoLinhaComercial {
    switch (this) {
      case PlanoContratoAdmin.free:
        return null;
      case PlanoContratoAdmin.mensal:
        return 'R\$ 99,90/mês';
      case PlanoContratoAdmin.trimestral:
        return 'R\$ 279,90/trimestre';
      case PlanoContratoAdmin.anual:
        return 'R\$ 999,90/ano';
    }
  }

  String get cadastroFraseComercial {
    switch (this) {
      case PlanoContratoAdmin.free:
        return 'Conheça o painel com acesso completo por 7 dias. Depois, escolha um plano pago para continuar.';
      case PlanoContratoAdmin.mensal:
        return 'Flexibilidade mensal. Liberação do acesso após pagamento confirmado.';
      case PlanoContratoAdmin.trimestral:
        return 'Economia em relação ao mensal. Liberação após pagamento confirmado.';
      case PlanoContratoAdmin.anual:
        return 'Melhor custo-benefício para operação contínua. Liberação após pagamento confirmado.';
    }
  }

  bool get cadastroDestaqueMelhorCustoBeneficio => this == PlanoContratoAdmin.anual;

  bool get cadastroDestaqueEconomiaVsMensal => this == PlanoContratoAdmin.trimestral;
}

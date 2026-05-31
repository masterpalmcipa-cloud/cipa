import '../../models/empresa.dart';
import '../../models/unidade_empresa.dart';
import '../../models/usuario_admin.dart';

/// Regras de bloqueio operacional pós-trial / assinatura SaaS (UI).
/// Plano `free` novo: 7 dias em `em_trial`; legado `gratuito` permanece liberado.
class SaasAccessPolicy {
  SaasAccessPolicy._();

  /// Rotas administrativas acessíveis sem plano ativo / com assinatura vencida — só login, escolha inicial e planos.
  static bool rotaLiberadaSemAssinaturaAtiva(String path) {
    var p = path;
    if (p.length > 1 && p.endsWith('/')) p = p.substring(0, p.length - 1);
    if (p == '/admin/login') return true;
    if (p == '/admin/verificar-email') return true;
    if (p == '/admin/onboarding-plano') return true;
    if (p == '/admin/assinatura') return true;
    if (p.startsWith('/admin/assinatura/')) return true;
    if (p == '/admin/master') return true;
    if (p == '/admin/marketing-site') return true;
    return false;
  }

  /// Precisa concluir escolha de plano no primeiro acesso (cadastro sem plano).
  static bool precisaOnboardingEscolhaPlano({
    required Empresa? empresa,
    required UsuarioAdmin? usuario,
  }) {
    if (usuario == null || !usuario.ativo) return false;
    final billing = empresa?.saasBilling;
    final stBloq =
        (usuario.assinaturaStatus ?? billing?.assinaturaStatus ?? '').trim().toLowerCase();
    if (stBloq == 'bloqueada_dono') return false;
    if (billing?.onboardingPlanoPendente == true) return true;
    final pc = (usuario.planoContrato ?? billing?.planoContrato ?? '').trim().toLowerCase();
    final st = (usuario.assinaturaStatus ?? billing?.assinaturaStatus ?? '').trim().toLowerCase();
    return pc == 'pendente_escolha' || st == 'pendente_escolha';
  }

  static bool _planoEhPago(String? plano) {
    final p = (plano ?? '').trim().toLowerCase();
    return p == 'mensal' || p == 'trimestral' || p == 'anual';
  }

  /// Operação (denúncias, apoio, empresas operacionais, etc.).
  static bool operacaoLiberada({
    required Empresa? empresa,
    required UsuarioAdmin? usuario,
  }) {
    if (usuario == null || !usuario.ativo) return false;
    if (usuario.isDonoApp) return true;

    final billing = empresa?.saasBilling;
    final plano = (billing?.planoContrato ?? usuario.planoContrato ?? 'free').trim().toLowerCase();
    final status =
        (billing?.assinaturaStatus ?? usuario.assinaturaStatus ?? 'pendente').trim().toLowerCase();

    /// Bloqueio manual pelo dono MasterPalm — volta a operar só com nova assinatura ou nova liberação manual.
    if (status == 'bloqueada_dono' || status == 'vencida') {
      return false;
    }

    if (plano == 'pendente_escolha' || status == 'pendente_escolha') {
      return false;
    }

    // Legado: plano free com assinatura "gratuito" (contínua) — mantém acesso.
    if (plano == 'free' && status == 'gratuito') return true;
    if (plano.isEmpty && status == 'gratuito') return true;

    // Plano free (novo cadastro): só durante em_trial ou após pagamento (ativa).
    if (plano == 'free' || plano.isEmpty) {
      if (status == 'ativa') {
        final exp = billing?.assinaturaExpiraEm ?? usuario.assinaturaExpiraEm;
        if (exp == null) return true;
        return DateTime.now().isBefore(exp);
      }
      if (status == 'em_trial') {
        final fim = billing?.trialFim ?? usuario.trialFim;
        if (fim == null) return false;
        return DateTime.now().isBefore(fim);
      }
      return false;
    }

    if (!_planoEhPago(plano)) return true;

    // Planos pagos: ativa com vigência; legado em_trial (antigo trial em plano pago).
    if (status == 'ativa') {
      final exp = billing?.assinaturaExpiraEm ?? usuario.assinaturaExpiraEm;
      if (exp == null) return true;
      return DateTime.now().isBefore(exp);
    }
    if (status == 'em_trial') {
      final fim = billing?.trialFim ?? usuario.trialFim;
      if (fim == null) return true;
      return DateTime.now().isBefore(fim);
    }
    if (status == 'gratuito') return true;

    return false;
  }

  /// Limite de filiais na subcoleção `unidades` (matriz = sem filiais cadastradas).
  /// Plano grátis / pendente: **0** filiais. Pago: **1** inclusa + [SaasBilling.filiaisSlotsPagos].
  /// Dono MasterPalm: valor alto para suporte (UI trata como cota ampliada).
  static int maxFiliaisAtivasPermitidas({
    required Empresa? empresa,
    required UsuarioAdmin? usuario,
  }) {
    if (usuario == null || !usuario.ativo) return 0;
    if (usuario.isDonoApp) return 999;
    final billing = empresa?.saasBilling;
    final stBloq =
        (billing?.assinaturaStatus ?? usuario.assinaturaStatus ?? '').trim().toLowerCase();
    if (stBloq == 'bloqueada_dono') return 0;
    final plano = (billing?.planoContrato ?? usuario.planoContrato ?? 'free').trim().toLowerCase();
    if (plano == 'free' || plano.isEmpty || plano == 'pendente_escolha') return 0;
    if (!_planoEhPago(plano)) return 0;
    final slots = billing?.filiaisSlotsPagos ?? usuario.filiaisSlotsPagos ?? 0;
    return 1 + slots;
  }

  /// Filiais que consomem cota: ativas no canal + pré-cadastros aguardando pagamento (não cancelados).
  static int countUnidadesOcupandoCota(List<UnidadeEmpresa> unidades) {
    return unidades.where((u) => u.ocupaCotaDeFiliaisNoPlano).length;
  }

  static bool precisaPagarNovaFilial({
    required Empresa? empresa,
    required UsuarioAdmin? usuario,
    required List<UnidadeEmpresa> unidades,
    required bool isNovaFilial,
  }) {
    if (!isNovaFilial) return false;
    final max = maxFiliaisAtivasPermitidas(empresa: empresa, usuario: usuario);
    if (max <= 0 || max >= 999) return false;
    return countUnidadesOcupandoCota(unidades) >= max;
  }
}

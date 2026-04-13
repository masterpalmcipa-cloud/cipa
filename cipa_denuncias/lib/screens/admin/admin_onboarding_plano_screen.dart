import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/errors/app_exception.dart';
import '../../models/plano_contrato_admin.dart';
import '../../providers/providers.dart';
import '../../widgets/common/app_brand_logo.dart';

/// Primeiro acesso após cadastro: escolha de plano (cadastro não exibe mais os planos).
class AdminOnboardingPlanoScreen extends ConsumerStatefulWidget {
  const AdminOnboardingPlanoScreen({super.key});

  @override
  ConsumerState<AdminOnboardingPlanoScreen> createState() => _AdminOnboardingPlanoScreenState();
}

class _AdminOnboardingPlanoScreenState extends ConsumerState<AdminOnboardingPlanoScreen> {
  PlanoContratoAdmin _selecionado = PlanoContratoAdmin.free;
  bool _processando = false;

  Future<void> _continuar() async {
    if (_processando) return;
    setState(() => _processando = true);
    try {
      final svc = ref.read(saasBillingServiceProvider);
      final escolha = _selecionado.firestoreValue;
      final res = await svc.concluirOnboardingPlano(escolha: escolha);
      final precisa = res['precisaCheckout'] == true;
      if (!mounted) return;
      if (!precisa) {
        // Evita corrida com SaasOperacionalGate: stream da empresa pode estar defasado
        // após a callable; sem invalidar, o gate pode reenviar a /admin/onboarding-plano e a
        // segunda chamada retorna "já foi concluída".
        ref.invalidate(empresaAdminStreamProvider);
        await ref.read(saasBillingServiceProvider).espelharBillingLegado();
        if (!mounted) return;
        context.go('/admin/dashboard');
        return;
      }
      var base = '';
      if (kIsWeb) {
        final u = Uri.base;
        if (u.hasScheme && (u.scheme == 'http' || u.scheme == 'https')) {
          base = u.origin;
        }
      }
      final tipo = res['tipoCheckout'] as String? ?? escolha;
      final url = await svc.criarCheckout(
        tipo: tipo,
        appBaseUrl: base.isEmpty ? null : base,
      );
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Complete o pagamento no Mercado Pago. Quando for aprovado, o painel será liberado automaticamente.',
          ),
        ),
      );
      context.go('/admin/assinatura');
    } on AppException catch (e) {
      if (!mounted) return;
      // Idempotência: escolha já persistida (ex.: duplo clique ou corrida com o gate).
      final msg = e.message.toLowerCase();
      if (msg.contains('já foi concluída') || msg.contains('ja foi concluida')) {
        ref.invalidate(empresaAdminStreamProvider);
        await ref.read(saasBillingServiceProvider).espelharBillingLegado();
        if (!mounted) return;
        context.go('/admin/dashboard');
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
      }
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Escolha seu plano'),
        automaticallyImplyLeading: false,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: AppBrandLogo(height: MediaQuery.sizeOf(context).width < 520 ? 80 : 100)),
                const SizedBox(height: 20),
                Text(
                  'Bem-vindo ao MasterPalm CIPA',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  'Esta escolha só aparece no primeiro acesso. O plano grátis inclui 7 dias de teste; '
                  'os planos Pro incluem 7 dias extras de bônus no primeiro pagamento (somente na primeira vez).',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (context, c) {
                    final wide = c.maxWidth >= 560;
                    final children = PlanoContratoAdmin.values
                        .map(
                          (p) => _PlanoOnboardingCard(
                            plano: p,
                            selecionado: p == _selecionado,
                            onTap: _processando ? null : () => setState(() => _selecionado = p),
                          ),
                        )
                        .toList();
                    if (wide) {
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: children
                            .map((w) => SizedBox(width: (c.maxWidth - 12) / 2, child: w))
                            .toList(),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < children.length; i++) ...[
                          if (i > 0) const SizedBox(height: 10),
                          children[i],
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: _processando ? null : _continuar,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  child: _processando
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Continuar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlanoOnboardingCard extends StatelessWidget {
  const _PlanoOnboardingCard({
    required this.plano,
    required this.selecionado,
    required this.onTap,
  });

  final PlanoContratoAdmin plano;
  final bool selecionado;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final preco = plano.precoLinhaComercial;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selecionado ? cs.primary : cs.outlineVariant,
              width: selecionado ? 2 : 1,
            ),
            color: selecionado ? cs.primaryContainer.withValues(alpha: 0.28) : cs.surfaceContainerHighest.withValues(alpha: 0.35),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    selecionado ? Icons.radio_button_checked : Icons.radio_button_off,
                    size: 22,
                    color: selecionado ? cs.primary : cs.outline,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      plano.labelComercial,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              if (preco != null) ...[
                const SizedBox(height: 6),
                Text(
                  preco,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ] else ...[
                const SizedBox(height: 6),
                Text(
                  '7 dias de teste',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                plano.cadastroFraseComercial,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.35),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

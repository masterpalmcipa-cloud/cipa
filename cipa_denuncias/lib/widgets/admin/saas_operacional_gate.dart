import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/saas/saas_access_policy.dart';
import '../../providers/providers.dart';
import '../common/user_facing_async_error.dart';

/// Bloqueia telas operacionais quando o trial/assinatura SaaS não permite uso.
class SaasOperacionalGate extends ConsumerWidget {
  const SaasOperacionalGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usuarioAsync = ref.watch(currentUsuarioAdminProvider);
    final empresaAsync = ref.watch(empresaAdminStreamProvider);

    return usuarioAsync.when(
      loading: () => child,
      error: (_, __) => child,
      data: (usuario) {
        if (usuario == null || !usuario.ativo) return child;
        return empresaAsync.when(
          loading: () => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Scaffold(
            body: UserFacingAsyncError(
              error: e,
              title: 'Dados da empresa',
              message: 'Não foi possível carregar os dados da empresa. Tente novamente em instantes.',
            ),
          ),
          data: (empresa) {
            final loc = GoRouterState.of(context).uri.path;
            if (SaasAccessPolicy.precisaOnboardingEscolhaPlano(empresa: empresa, usuario: usuario)) {
              if (loc != '/admin/onboarding-plano') {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!context.mounted) return;
                  context.go('/admin/onboarding-plano');
                });
                return const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              return child;
            }
            if (SaasAccessPolicy.operacaoLiberada(empresa: empresa, usuario: usuario)) {
              return child;
            }
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!context.mounted) return;
              final loc = GoRouterState.of(context).uri.path;
              if (loc != '/admin/assinatura' && !loc.startsWith('/admin/assinatura/')) {
                context.go('/admin/assinatura');
              }
            });
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          },
        );
      },
    );
  }
}

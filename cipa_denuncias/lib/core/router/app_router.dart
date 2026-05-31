import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../constants/masterpalm_dono.dart';
import '../../providers/providers.dart';
import '../../screens/admin/admin_assinatura_screen.dart';
import '../../screens/admin/admin_verificar_email_screen.dart';
import '../../screens/admin/admin_configuracao_screen.dart';
import '../../screens/admin/admin_dashboard_screen.dart';
import '../../screens/admin/admin_relatorio_consolidado_screen.dart';
import '../../screens/admin/admin_master_screen.dart';
import '../../screens/admin/admin_denuncia_detail_screen.dart';
import '../../screens/admin/admin_denuncias_list_screen.dart';
import '../../screens/admin/admin_empresa_form_screen.dart';
import '../../screens/admin/admin_empresas_screen.dart';
import '../../screens/admin/admin_login_screen.dart';
import '../../screens/admin/admin_onboarding_plano_screen.dart';
import '../../screens/admin/admin_politica_compliance_form_screen.dart';
import '../../screens/admin/admin_politicas_compliance_list_screen.dart';
import '../../screens/admin/admin_psico_sessao_screen.dart';
import '../../screens/admin/admin_psico_sessoes_list_screen.dart';
import '../../models/denuncia_sucesso_extra.dart';
import '../../models/psico_chat_access.dart';
import '../../models/psico_sucesso_extra.dart';
import '../../screens/public/public_acompanhamento_screen.dart';
import '../../screens/public/public_denuncia_screen.dart';
import '../../screens/public/public_denuncia_success_screen.dart';
import '../../screens/public/public_psico_chat_screen.dart';
import '../../screens/public/public_psico_entrada_screen.dart';
import '../../screens/public/privacidade_lgpd_screen.dart';
import '../../screens/public/termos_de_uso_screen.dart';
import '../../screens/public/public_psico_sucesso_screen.dart';
import '../../screens/public/public_politica_detail_screen.dart';
import '../../screens/public/public_politicas_list_screen.dart';
import '../../screens/admin/admin_marketing_site_screen.dart';
import '../../screens/marketing/cipa_landing_screen.dart';
import '../../screens/splash_screen.dart';
import '../../widgets/admin/saas_operacional_gate.dart';

/// Raiz do app — usada por GoRouter e por notificações push (FCM) para obter contexto.
final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Na web, usa o caminho real da barra de endereços (deep link para /d/slug).
String _webInitialLocation() {
  try {
    var path = Uri.base.path.replaceAll(RegExp(r'/+'), '/');
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (path.isEmpty || path == '/') return '/';
    final q = Uri.base.query;
    return q.isEmpty ? path : '$path?$q';
  } catch (_) {
    return '/';
  }
}

/// Destinos seguros após login ou quando já autenticado na tela de login.
String? _decodeNextPath(Uri uri) {
  final raw = uri.queryParameters['next'];
  if (raw == null || raw.isEmpty) return null;
  try {
    final p = Uri.decodeFull(raw);
    if (p.startsWith('/d/') || p.startsWith('/admin/')) {
      if (!p.contains('://') && !p.contains('..')) return p;
    }
  } catch (_) {}
  return null;
}

/// Preferir [FirebaseAuth.instance.currentUser] — após [User.reload] o stream [authStateChanges] pode permanecer defasado na web.
bool _emailVerificadoNoAuth(User? streamUser) {
  final live = FirebaseAuth.instance.currentUser;
  if (live != null) return live.emailVerified;
  return streamUser?.emailVerified ?? false;
}

final goRouterProvider = Provider<GoRouter>((ref) {
  // Não usar ref.watch(auth...) aqui: recriaria o GoRouter a cada login e resetaria
  // a rota para initialLocation (sumindo de /d/slug). O refreshListenable já reexecuta redirect.
  final refresh = ref.watch(routerRefreshListenableProvider);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: kIsWeb ? _webInitialLocation() : '/',
    debugLogDiagnostics: false,
    refreshListenable: refresh,
    redirect: (context, state) {
      var path = state.uri.path;
      if (path.length > 1 && path.endsWith('/')) {
        path = path.substring(0, path.length - 1);
        final q = state.uri.query;
        return q.isEmpty ? path : '$path?$q';
      }

      final authAsync = ref.read(authStateProvider);
      final adminAsync = ref.read(currentUsuarioAdminProvider);

      final loggingIn = path == '/admin/login';
      final isAdminArea = path.startsWith('/admin') && !loggingIn;

      if (authAsync.isLoading) return null;

      final user = authAsync.valueOrNull;

      // Canal público (denúncia, políticas publicadas, apoio): nunca redirecionar para o painel admin.
      if (path.startsWith('/d/') || path == '/acompanhar') {
        return null;
      }

      if (path == '/privacidade' || path == '/termos') {
        return null;
      }

      if (!loggingIn && isAdminArea && user == null) {
        return '/admin/login?next=${Uri.encodeComponent(path)}';
      }

      if (loggingIn && user != null) {
        if (adminAsync.isLoading) return null;
        final admin = adminAsync.valueOrNull;
        if (admin != null && admin.ativo) {
          if (!_emailVerificadoNoAuth(user)) {
            return '/admin/verificar-email';
          }
          final next = _decodeNextPath(state.uri);
          if (next != null) return next;
          return '/admin/dashboard';
        }
        return null;
      }

      if (isAdminArea && user != null) {
        if (adminAsync.isLoading) return null;
        final admin = adminAsync.valueOrNull;
        if (admin == null || !admin.ativo) {
          return '/admin/login';
        }
        final verificandoEmail = path == '/admin/verificar-email';
        if (!_emailVerificadoNoAuth(user) && isAdminArea && !verificandoEmail) {
          return '/admin/verificar-email';
        }
        if (_emailVerificadoNoAuth(user) && verificandoEmail) {
          return '/admin/dashboard';
        }
      }

      if ((path == '/admin/master' || path == '/admin/marketing-site') && user != null) {
        if (adminAsync.isLoading) return null;
        final admin = adminAsync.valueOrNull;
        final dono = admin != null && MasterpalmDono.matchesEmail(user.email);
        if (!dono) return '/admin/dashboard';
      }

      return null;
    },
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.link_off_outlined, size: 48, color: Theme.of(context).colorScheme.outline),
              const SizedBox(height: 16),
              Text(
                'Página não encontrada',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              SelectableText(
                state.uri.path,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => GoRouter.of(context).go('/'),
                child: const Text('Ir ao início'),
              ),
            ],
          ),
        ),
      ),
    ),
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => kIsWeb ? const CipaLandingScreen() : const SplashScreen(),
      ),
      GoRoute(
        path: '/privacidade',
        builder: (context, state) => const PrivacidadeLgpdScreen(),
      ),
      GoRoute(
        path: '/termos',
        builder: (context, state) => const TermosDeUsoScreen(),
      ),
      GoRoute(
        path: '/acompanhar',
        builder: (context, state) {
          final p = state.uri.queryParameters['p'] ?? '';
          return PublicAcompanhamentoScreen(protocoloInicial: p);
        },
      ),
      GoRoute(
        path: '/d/:slug/apoio-psico/chat/:sessionId',
        builder: (context, state) {
          final extra = state.extra;
          final token = extra is PsicoChatAccess
              ? extra.accessToken
              : (extra is PsicoSucessoExtra ? extra.accessToken : '');
          return PublicPsicoChatScreen(
            slug: state.pathParameters['slug'] ?? '',
            sessionId: state.pathParameters['sessionId'] ?? '',
            accessToken: token,
          );
        },
      ),
      GoRoute(
        path: '/d/:slug/apoio-psico/sucesso',
        builder: (context, state) {
          final slug = state.pathParameters['slug'] ?? '';
          final extra = state.extra;
          if (extra is PsicoSucessoExtra) {
            return PublicPsicoSucessoScreen(
              slug: slug,
              sessionId: extra.sessionId,
              protocolo: extra.protocolo,
              pinAcompanhamento: extra.pinAcompanhamento,
              accessToken: extra.accessToken,
            );
          }
          return PublicPsicoSucessoScreen(
            slug: slug,
            sessionId: '',
            protocolo: '',
            pinAcompanhamento: '',
          );
        },
      ),
      GoRoute(
        path: '/d/:slug/apoio-psico',
        builder: (context, state) => PublicPsicoEntradaScreen(
          slug: state.pathParameters['slug'] ?? '',
        ),
      ),
      GoRoute(
        path: '/d/:slug/politicas/:politicaId',
        builder: (context, state) => PublicPoliticaDetailScreen(
          slug: state.pathParameters['slug'] ?? '',
          politicaId: state.pathParameters['politicaId'] ?? '',
        ),
      ),
      GoRoute(
        path: '/d/:slug/politicas',
        builder: (context, state) => PublicPoliticasListScreen(
          slug: state.pathParameters['slug'] ?? '',
        ),
      ),
      GoRoute(
        path: '/d/:slug',
        builder: (context, state) {
          final slug = state.pathParameters['slug'] ?? '';
          return PublicDenunciaScreen(
            slug: slug,
            unidadeSlugQuery: state.uri.queryParameters['u'],
          );
        },
        routes: [
          GoRoute(
            path: 'sucesso',
            builder: (context, state) {
              final protocoloQuery = state.uri.queryParameters['p'] ?? '';
              final extra = state.extra;
              if (extra is DenunciaSucessoExtra) {
                return PublicDenunciaSuccessScreen(
                  protocolo: extra.protocolo,
                  pinAcompanhamento: extra.pinAcompanhamento,
                );
              }
              return PublicDenunciaSuccessScreen(
                protocolo: protocoloQuery,
                pinAcompanhamento: '',
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: '/admin/login',
        builder: (context, state) => const AdminLoginScreen(),
      ),
      GoRoute(
        path: '/admin/verificar-email',
        builder: (context, state) => const AdminVerificarEmailScreen(),
      ),
      GoRoute(
        path: '/admin/assinatura',
        builder: (context, state) => const AdminAssinaturaScreen(),
      ),
      GoRoute(
        path: '/admin/master',
        builder: (context, state) => const AdminMasterScreen(),
      ),
      GoRoute(
        path: '/admin/marketing-site',
        builder: (context, state) => const AdminMarketingSiteScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => SaasOperacionalGate(child: child),
        routes: [
          GoRoute(
            path: '/admin/onboarding-plano',
            builder: (context, state) => const AdminOnboardingPlanoScreen(),
          ),
          GoRoute(
            path: '/admin/dashboard',
            builder: (context, state) => const AdminDashboardScreen(),
          ),
          GoRoute(
            path: '/admin/relatorio-consolidado',
            builder: (context, state) => const AdminRelatorioConsolidadoScreen(),
          ),
          GoRoute(
            path: '/admin/configuracao',
            builder: (context, state) => const AdminConfiguracaoScreen(),
          ),
          GoRoute(
            path: '/admin/politicas-compliance',
            builder: (context, state) => const AdminPoliticasComplianceListScreen(),
            routes: [
              GoRoute(
                path: 'nova',
                builder: (context, state) => const AdminPoliticaComplianceFormScreen(
                  key: ValueKey('politica-nova'),
                ),
              ),
              GoRoute(
                path: ':politicaId',
                builder: (context, state) {
                  final id = state.pathParameters['politicaId'] ?? '';
                  return AdminPoliticaComplianceFormScreen(
                    key: ValueKey('politica-$id'),
                    politicaId: id,
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: '/admin/denuncias',
            builder: (context, state) => const AdminDenunciasListScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) {
                  final id = state.pathParameters['id'] ?? '';
                  return AdminDenunciaDetailScreen(denunciaId: id);
                },
              ),
            ],
          ),
          GoRoute(
            path: '/admin/apoio-psico',
            builder: (context, state) => const AdminPsicoSessoesListScreen(),
            routes: [
              GoRoute(
                path: ':sessionId',
                builder: (context, state) {
                  final id = state.pathParameters['sessionId'] ?? '';
                  return AdminPsicoSessaoScreen(sessionId: id);
                },
              ),
            ],
          ),
          GoRoute(
            path: '/admin/empresas',
            builder: (context, state) => const AdminEmpresasScreen(),
            routes: [
              GoRoute(
                path: 'nova',
                builder: (context, state) => const AdminEmpresaFormScreen(),
              ),
              GoRoute(
                path: ':id/editar',
                builder: (context, state) {
                  final id = state.pathParameters['id'] ?? '';
                  return AdminEmpresaFormScreen(empresaId: id);
                },
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

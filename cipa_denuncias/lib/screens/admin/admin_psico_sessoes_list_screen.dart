import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/psico_sessao.dart';
import '../../providers/providers.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/loading_view.dart';
import '../../widgets/common/user_facing_async_error.dart';

final _adminPsicoSessoesProvider = StreamProvider.autoDispose<List<PsicoSessao>>((ref) {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  if (u == null || !u.ativo) return Stream.value([]);
  return ref.watch(psicoSessaoRepositoryProvider).streamSessoesAdmin(u.empresaId);
});

class AdminPsicoSessoesListScreen extends ConsumerWidget {
  const AdminPsicoSessoesListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_adminPsicoSessoesProvider);
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Apoio psicológico'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/dashboard'),
        ),
      ),
      drawer: AdminDrawer(usuario: usuario),
      body: async.when(
        data: (list) {
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Nenhuma sessão de apoio ainda.',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final s = list[i];
              return ListTile(
                leading: Icon(
                  Icons.chat_bubble_outline,
                  color: s.status == PsicoSessaoStatus.encerrada
                      ? Theme.of(context).colorScheme.outline
                      : Theme.of(context).colorScheme.primary,
                ),
                title: Text(
                  (s.protocolo != null && s.protocolo!.trim().isNotEmpty)
                      ? s.protocolo!.trim()
                      : (s.id.length > 12 ? '${s.id.substring(0, 8)}…' : s.id),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                ),
                subtitle: Text('${s.empresaSlug} · ${s.status.labelPt}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/admin/apoio-psico/${s.id}'),
              );
            },
          );
        },
        loading: () => const LoadingView(message: 'Carregando sessões…'),
        error: (e, _) => UserFacingAsyncError(
          error: e,
          title: 'Sessões',
          onRetry: () => ref.invalidate(_adminPsicoSessoesProvider),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../models/politica_compliance.dart';
import '../../models/usuario_admin.dart';
import '../../providers/providers.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/loading_view.dart';
import '../../widgets/common/user_facing_async_error.dart';

final _adminPoliticasComplianceProvider = StreamProvider.autoDispose<List<PoliticaCompliance>>((ref) {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  if (u == null || !u.ativo) return Stream.value([]);
  return ref.watch(politicaComplianceRepositoryProvider).streamTodasOrdenadasPorAtualizacao(u.empresaId);
});

class AdminPoliticasComplianceListScreen extends ConsumerWidget {
  const AdminPoliticasComplianceListScreen({super.key});

  static String _fmtData(DateTime? d) {
    if (d == null) return '—';
    return DateFormat('dd/MM/yyyy HH:mm').format(d.toLocal());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_adminPoliticasComplianceProvider);
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;
    final podeEditar = usuario?.podeAdministrarTenant ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Políticas de compliance'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/dashboard'),
        ),
      ),
      drawer: AdminDrawer(usuario: usuario),
      floatingActionButton: podeEditar
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/admin/politicas-compliance/nova'),
              icon: const Icon(Icons.add),
              label: const Text('Nova política'),
            )
          : null,
      body: async.when(
        data: (list) {
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.policy_outlined,
                      size: 48,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Nenhuma política cadastrada.',
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      podeEditar
                          ? 'Use o botão acima para criar documentos como código de conduta ou políticas internas.'
                          : 'Apenas administradores do tenant podem cadastrar políticas.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final p = list[i];
              return ListTile(
                title: Text(
                  p.titulo.isNotEmpty ? p.titulo : '(Sem título)',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        p.tipo.labelPt,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                      Text(
                        '· v${p.versao}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                      Text(
                        '· ${_fmtData(p.updatedAt)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                      _StatusChip(
                        label: p.ativo ? 'Ativa' : 'Inativa',
                        positive: p.ativo,
                      ),
                      _StatusChip(
                        label: p.publicado ? 'Publicada' : 'Rascunho',
                        positive: p.publicado,
                      ),
                    ],
                  ),
                ),
                trailing: podeEditar
                    ? PopupMenuButton<String>(
                        onSelected: (v) async {
                          if (v == 'toggle') {
                            await _toggleAtivo(context, ref, usuario, p);
                          }
                        },
                        itemBuilder: (ctx) => [
                          PopupMenuItem(
                            value: 'toggle',
                            child: Text(p.ativo ? 'Desativar' : 'Ativar'),
                          ),
                        ],
                      )
                    : const Icon(Icons.chevron_right),
                onTap: () => context.push('/admin/politicas-compliance/${p.id}'),
              );
            },
          );
        },
        loading: () => const LoadingView(message: 'Carregando políticas…'),
        error: (e, _) => UserFacingAsyncError(
          error: e,
          title: 'Políticas',
          onRetry: () => ref.invalidate(_adminPoliticasComplianceProvider),
        ),
      ),
    );
  }

  Future<void> _toggleAtivo(
    BuildContext context,
    WidgetRef ref,
    UsuarioAdmin? usuario,
    PoliticaCompliance p,
  ) async {
    final uid = ref.read(firebaseAuthProvider).currentUser?.uid;
    final eid = usuario?.empresaId ?? '';
    if (uid == null || eid.isEmpty) return;
    try {
      await ref.read(politicaComplianceRepositoryProvider).definirAtivo(
            eid,
            p.id,
            !p.ativo,
            uid,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(!p.ativo ? 'Política ativada.' : 'Política desativada.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível alterar: $e')),
        );
      }
    }
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.positive});

  final String label;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: positive ? scheme.primaryContainer.withValues(alpha: 0.6) : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: positive ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
            ),
      ),
    );
  }
}

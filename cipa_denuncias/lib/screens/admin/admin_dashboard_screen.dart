import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/date_utils.dart';
import '../../models/denuncia.dart';
import '../../models/enums.dart';
import '../../providers/providers.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/loading_view.dart';
import '../../widgets/common/priority_badge.dart';
import '../../widgets/common/status_chip.dart';
import '../../widgets/common/user_facing_async_error.dart';

final _dashboardDenunciasProvider = FutureProvider.autoDispose<List<Denuncia>>((ref) async {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  if (u == null || !u.ativo) return [];
  return ref.read(denunciaRepositoryProvider).fetchForDashboard(u.empresaId);
});

class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_dashboardDenunciasProvider);
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Painel'),
        actions: [
          IconButton(
            onPressed: () {
              final dark = Theme.of(context).brightness == Brightness.dark;
              ref.read(themeModeProvider.notifier).state =
                  dark ? ThemeMode.light : ThemeMode.dark;
            },
            icon: Icon(
              Theme.of(context).brightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
            tooltip: Theme.of(context).brightness == Brightness.dark
                ? 'Tema claro'
                : 'Tema escuro',
          ),
          IconButton(
            onPressed: () async {
              await ref.read(authRepositoryProvider).signOut();
              if (context.mounted) context.go('/admin/login');
            },
            icon: const Icon(Icons.logout),
            tooltip: 'Sair',
          ),
        ],
      ),
      drawer: AdminDrawer(usuario: usuario),
      body: async.when(
        data: (list) {
          final total = list.length;
          final recebidas = list.where((d) => d.status == StatusDenuncia.recebida).length;
          final analise = list.where((d) => d.status == StatusDenuncia.emAnalise).length;
          final resolvidas = list.where((d) => d.status == StatusDenuncia.resolvida).length;
          final arquivadas = list.where((d) => d.status == StatusDenuncia.arquivada).length;

          final recent = [...list]..sort((a, b) {
              final da = a.createdAt ?? DateTime(1970);
              final db = b.createdAt ?? DateTime(1970);
              return db.compareTo(da);
            });

          final trialBanner =
              usuario != null && usuario.emPeriodoTrialGratis && usuario.trialFim != null;

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(_dashboardDenunciasProvider),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Visão geral',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
                if (trialBanner) ...[
                  const SizedBox(height: 12),
                  Card(
                    color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.45),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.schedule_outlined, color: Theme.of(context).colorScheme.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Período de teste: termina em ${formatDateTimePt(usuario.trialFim)}. '
                                  'Após essa data, é necessário concluir a assinatura (Mercado Pago) em Assinatura MasterPalm para manter o acesso operacional.',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                TextButton(
                                  onPressed: () => context.push('/admin/assinatura'),
                                  child: const Text('Abrir assinatura e planos'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: usuario == null || usuario.empresaId.isEmpty
                      ? null
                      : () async {
                          final e = await ref.read(empresaRepositoryProvider).getById(usuario.empresaId);
                          if (!context.mounted) return;
                          final slug = e?.slug.trim() ?? '';
                          if (slug.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Configure o slug da empresa antes de abrir o canal público.'),
                              ),
                            );
                            return;
                          }
                          context.push('/d/$slug');
                        },
                  icon: const Icon(Icons.post_add_outlined),
                  label: const Text('Nova denúncia (canal público)'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _StatCard(title: 'Total', value: '$total', icon: Icons.inbox),
                    _StatCard(title: 'Recebidas', value: '$recebidas', icon: Icons.mark_email_unread_outlined),
                    _StatCard(title: 'Em análise', value: '$analise', icon: Icons.search),
                    _StatCard(title: 'Resolvidas', value: '$resolvidas', icon: Icons.check_circle_outline),
                    _StatCard(title: 'Arquivadas', value: '$arquivadas', icon: Icons.archive_outlined),
                  ],
                ),
                const SizedBox(height: 28),
                FilledButton.tonalIcon(
                  onPressed: () => context.push('/admin/denuncias'),
                  icon: const Icon(Icons.list_alt),
                  label: const Text('Ver todas as denúncias'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    alignment: Alignment.center,
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => context.push('/admin/apoio-psico'),
                  icon: const Icon(Icons.psychology_outlined),
                  label: const Text('Apoio psicológico (sessões)'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                  ),
                ),
                const SizedBox(height: 28),
                Row(
                  children: [
                    Text('Recentes', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                    const Spacer(),
                    TextButton(
                      onPressed: () => context.push('/admin/denuncias'),
                      child: const Text('Abrir lista'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (recent.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Nenhuma denúncia ainda.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ),
                  )
                else
                  ...recent.take(6).map((d) {
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(d.protocolo, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          '${d.categoria.labelPt} · ${d.empresaSlug}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            StatusChip(status: d.status),
                            const SizedBox(width: 8),
                            PriorityBadge(prioridade: d.prioridade),
                          ],
                        ),
                        onTap: () => context.push('/admin/denuncias/${d.id}'),
                      ),
                    );
                  }),
              ],
            ),
          );
        },
        loading: () => const LoadingView(message: 'Carregando dados…'),
        error: (e, _) => UserFacingAsyncError(
          error: e,
          title: 'Painel indisponível',
          message: 'Não foi possível carregar o painel. Verifique a conexão e tente novamente.',
          onRetry: () => ref.invalidate(_dashboardDenunciasProvider),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.title, required this.value, required this.icon});

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 22, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 8),
              Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              Text(title, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/compliance/compliance_aggregated_period.dart';
import '../../core/utils/firestore_error_ui.dart';
import '../../core/compliance/compliance_dashboard_metrics.dart';
import '../../core/utils/date_utils.dart';
import '../../models/denuncia.dart';
import '../../models/enums.dart';
import '../../models/usuario_admin.dart';
import '../../providers/providers.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/loading_view.dart';
import '../../widgets/common/priority_badge.dart';
import '../../widgets/common/status_chip.dart';
import '../../widgets/common/email_verification_required_panel.dart';
import '../../widgets/common/user_facing_async_error.dart';

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  DashboardPeriodFilter _periodo = DashboardPeriodFilter.dias30;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(denunciasDashboardSampleProvider);
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;
    final aggWin = ref.watch(complianceAggregatedWindowsProvider(_periodo));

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
        data: (list) => _buildBody(context, list, usuario, aggWin),
        loading: () => const LoadingView(message: 'Carregando dados…'),
        error: (e, _) {
          final u = FirebaseAuth.instance.currentUser;
          if (FirestoreErrorUi.isPermissionDenied(e) && u != null && !u.emailVerified) {
            return EmailVerificationRequiredPanel(
              onRefreshed: () {
                ref.invalidate(denunciasDashboardSampleProvider);
                ref.invalidate(complianceAggregatedWindowsProvider(_periodo));
              },
            );
          }
          return UserFacingAsyncError(
            error: e,
            title: 'Painel indisponível',
            message: 'Não foi possível carregar o painel. Verifique a conexão e tente novamente.',
            onRetry: () {
              ref.invalidate(denunciasDashboardSampleProvider);
              ref.invalidate(complianceAggregatedWindowsProvider(_periodo));
            },
          );
        },
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    List<Denuncia> list,
    UsuarioAdmin? usuario,
    AsyncValue<ComplianceAggregatedWindows> aggWinAsync,
  ) {
    final now = DateTime.now();
    final w = ComplianceDashboardMetrics.windowForFilter(_periodo, now);
    final wPrev = ComplianceDashboardMetrics.previousWindow(_periodo, now);

    final cohort = ComplianceDashboardMetrics.cohortCreatedInWindow(list, w);
    final cohortPrev =
        wPrev != null ? ComplianceDashboardMetrics.cohortCreatedInWindow(list, wPrev) : <Denuncia>[];

    final win = aggWinAsync.valueOrNull;
    final agg = win?.current;
    final aggPrev = win?.previous;

    final useAgg = agg != null &&
        w != null &&
        ComplianceAggregatedPeriod.shouldPreferAggregated(agg: agg, sample: list, window: w);

    final usePrevAgg = useAgg && aggPrev != null && aggPrev.cohortTotalCriadas > 0;

    final agActive = useAgg ? agg : null;
    final prevActive = usePrevAgg ? aggPrev : null;

    final abertas = agActive?.countAbertas() ??
        cohort.where((d) => d.status.isAbertaCompliance).length;
    final abertasPrev = prevActive?.countAbertas() ??
        cohortPrev.where((d) => d.status.isAbertaCompliance).length;

    final conclRes = agActive?.countConclRes() ??
        cohort
            .where((d) => d.status == StatusDenuncia.concluida || d.status == StatusDenuncia.resolvida)
            .length;
    final conclResPrev = prevActive?.countConclRes() ??
        cohortPrev
            .where((d) => d.status == StatusDenuncia.concluida || d.status == StatusDenuncia.resolvida)
            .length;

    final arquiv = agActive?.countArquivadas() ??
        cohort.where((d) => d.status == StatusDenuncia.arquivada).length;
    final arquivPrev =
        prevActive?.countArquivadas() ?? cohortPrev.where((d) => d.status == StatusDenuncia.arquivada).length;

    final byStatus =
        agActive?.mapStatusEnums() ?? ComplianceDashboardMetrics.countByStatus(cohort);
    final byPri =
        agActive?.mapPrioridadeEnums() ?? ComplianceDashboardMetrics.countByPrioridade(cohort);
    final byCat =
        agActive?.mapCategoriaEnums() ?? ComplianceDashboardMetrics.countByCategoria(cohort);
    final byUn = agActive?.byUnidade ?? ComplianceDashboardMetrics.countByUnidade(cohort);

    final dur = agActive != null
        ? (
            mediaAtePrimeiraAnalise: agActive.meanPrimeiraAnalise(),
            nPrimeiraAnalise: agActive.nPrimeiraAnalise,
            mediaAteConclusao: agActive.meanConclusao(),
            nConclusao: agActive.nConclusao,
            mediaAteArquivamento: agActive.meanArquivamento(),
            nArquivamento: agActive.nArquivamento,
          )
        : ComplianceDashboardMetrics.computeMeanDurations(cohort);

    final trialBanner =
        usuario != null && usuario.emPeriodoTrialGratis && usuario.trialFim != null;

    final recent = [...list]..sort((a, b) {
        final da = a.createdAt ?? DateTime(1970);
        final db = b.createdAt ?? DateTime(1970);
        return db.compareTo(da);
      });

    final baseCohortN = agActive?.cohortTotalCriadas ?? cohort.length;

    final periodoLabel = w == null
        ? 'Toda a amostra carregada (até $kDashboardDenunciasSampleCap registros mais recentes)'
        : agActive != null
            ? 'Fonte: agregação diária (dias civis America/São Paulo). Soma dos documentos nesse recorte; pode diferir levemente da coorte por timestamp da amostra nas bordas do período.'
            : 'Registros com data de criação entre ${formatDateTimePt(w.start)} e ${formatDateTimePt(w.end)}';

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(denunciasDashboardSampleProvider);
        ref.invalidate(complianceAggregatedWindowsProvider(_periodo));
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Visão geral',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            agActive != null
                ? 'Painel de compliance — totais via agregação server-side (sem teto de $kDashboardDenunciasSampleCap para o período).'
                : 'Painel de compliance — leitura gerencial sobre a amostra sincronizada (máx. $kDashboardDenunciasSampleCap).',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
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
          Text(
            'Período das métricas',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: DashboardPeriodFilter.values.map((f) {
              final sel = _periodo == f;
              return FilterChip(
                label: Text(f.labelPt),
                selected: sel,
                onSelected: (_) => setState(() => _periodo = f),
              );
            }).toList(),
          ),
          const SizedBox(height: 6),
          Text(
            periodoLabel,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Resumo do período',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Base: $baseCohortN denúncia(s) no recorte (${agActive != null ? 'agregado' : 'amostra'}).',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  _metricRow(
                    context,
                    'Abertas (status atual)',
                    abertas,
                    _trend(abertas, abertasPrev),
                  ),
                  _metricRow(
                    context,
                    'Concluídas / resolvidas (status atual)',
                    conclRes,
                    _trend(conclRes, conclResPrev),
                  ),
                  _metricRow(
                    context,
                    'Arquivadas (status atual)',
                    arquiv,
                    _trend(arquiv, arquivPrev),
                  ),
                  if (wPrev != null && cohortPrev.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Comparativo: período anterior equivalente (${cohortPrev.length} registro(s) na amostra).',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.outline,
                          ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Distribuição no período',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  Text('Por status', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  ..._nonZeroMapRows(
                    context,
                    byStatus.map((k, v) => MapEntry(k.labelPt, v)),
                  ),
                  const SizedBox(height: 12),
                  Text('Por prioridade', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  ..._nonZeroMapRows(
                    context,
                    byPri.map((k, v) => MapEntry(k.labelPt, v)),
                  ),
                  const SizedBox(height: 12),
                  Text('Por categoria', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  ..._nonZeroMapRows(
                    context,
                    byCat.map((k, v) => MapEntry(k.labelPt, v)),
                  ),
                  const SizedBox(height: 12),
                  Text('Por unidade / setor', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  ..._sortedStringMapRows(context, byUn),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tempos médios (etapas registradas)',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Usa o mapa etapasStatusEm quando existir. Denúncias antigas sem etapas não entram na média.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  _durationRow(
                    context,
                    'Até triagem / 1ª análise ou investigação (menor data entre etapas)',
                    dur.mediaAtePrimeiraAnalise,
                    dur.nPrimeiraAnalise,
                  ),
                  const SizedBox(height: 8),
                  _durationRow(
                    context,
                    'Até conclusão (concluída ou resolvida)',
                    dur.mediaAteConclusao,
                    dur.nConclusao,
                  ),
                  const SizedBox(height: 8),
                  _durationRow(
                    context,
                    'Até arquivamento',
                    dur.mediaAteArquivamento,
                    dur.nArquivamento,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 20, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      agActive != null
                          ? 'Agregação ativa: métricas do período usam documentos diários mantidos pelo backend (Cloud Functions). '
                              'A lista “Recentes” abaixo continua limitada à amostra para performance.'
                          : 'Limite: até $kDashboardDenunciasSampleCap denúncias mais recentes são carregadas. '
                              'Após backfill/rebuild dos agregados diários, o painel passa a preferir totais agregados quando confiáveis.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ),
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
              Text(
                'Recentes',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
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
  }

  Widget _metricRow(BuildContext context, String label, int value, String trendText) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          Text(
            '$value',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: Text(
              trendText,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  String _trend(int current, int previous) {
    if (_periodo == DashboardPeriodFilter.todos) {
      return '';
    }
    final t = IntTrend(current: current, previous: previous);
    final p = t.percentChange;
    if (p == null) {
      if (previous == 0 && current > 0) return '↑ vs anterior (base 0)';
      return '→ vs anterior';
    }
    final sign = p >= 0 ? '+' : '';
    return '${t.arrow} $sign${p.toStringAsFixed(0)}% vs anterior';
  }

  List<Widget> _nonZeroMapRows(BuildContext context, Map<String, int> m) {
    final entries = m.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (entries.isEmpty) {
      return [
        Text(
          'Nenhum registro neste recorte.',
          style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 13),
        ),
      ];
    }
    return entries
        .map(
          (e) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Expanded(child: Text(e.key, style: const TextStyle(fontSize: 13))),
                Text('${e.value}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              ],
            ),
          ),
        )
        .toList();
  }

  List<Widget> _sortedStringMapRows(BuildContext context, Map<String, int> m) {
    final entries = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    if (entries.every((e) => e.value == 0)) {
      return [
        Text(
          'Sem dados.',
          style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 13),
        ),
      ];
    }
    return entries
        .where((e) => e.value > 0)
        .map(
          (e) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Expanded(child: Text(e.key, style: const TextStyle(fontSize: 13))),
                Text('${e.value}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              ],
            ),
          ),
        )
        .toList();
  }

  Widget _durationRow(
    BuildContext context,
    String label,
    Duration? mean,
    int n,
  ) {
    final text = ComplianceDashboardMetrics.formatDurationPt(mean, sampleSize: n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 2),
        Text(
          n == 0 ? 'Dados insuficientes (sem etapasStatusEm no recorte)' : text,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
        if (n > 0)
          Text(
            'Base: $n caso(s)',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
      ],
    );
  }
}

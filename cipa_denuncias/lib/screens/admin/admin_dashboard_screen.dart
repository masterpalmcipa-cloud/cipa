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
import '../../models/psico_sessao.dart';
import '../../models/usuario_admin.dart';
import '../../providers/providers.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/loading_view.dart';
import '../../widgets/common/priority_badge.dart';
import '../../widgets/common/status_chip.dart';
import '../../widgets/common/email_verification_required_panel.dart';
import '../../widgets/common/user_facing_async_error.dart';

/// Sessões de apoio psicológico para indicadores do painel (somente leitura).
final _dashboardPsicoSessoesProvider = StreamProvider.autoDispose<List<PsicoSessao>>((ref) {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  if (u == null || u.empresaId.isEmpty) return Stream.value(const []);
  return ref.watch(psicoSessaoRepositoryProvider).streamSessoesAdmin(u.empresaId);
});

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
    final psicoAsync = ref.watch(_dashboardPsicoSessoesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Início'),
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
        data: (list) => _buildBody(context, list, usuario, aggWin, psicoAsync),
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
    AsyncValue<List<PsicoSessao>> psicoAsync,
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
    final planoVencido =
        (usuario?.assinaturaStatus ?? '').trim().toLowerCase() == 'vencida';

    final quickAbertas = list.where((d) => d.status == StatusDenuncia.recebida).length;
    final quickEmAnalise = list
        .where(
          (d) =>
              d.status == StatusDenuncia.triagem ||
              d.status == StatusDenuncia.emAnalise ||
              d.status == StatusDenuncia.emInvestigacao ||
              d.status == StatusDenuncia.aguardandoDecisao,
        )
        .length;
    final quickConcluidas = list
        .where(
          (d) => d.status == StatusDenuncia.concluida || d.status == StatusDenuncia.resolvida,
        )
        .length;
    final psicoList = psicoAsync.valueOrNull ?? const <PsicoSessao>[];
    final psicoAtivas = psicoList
        .where(
          (s) =>
              s.status == PsicoSessaoStatus.aberta || s.status == PsicoSessaoStatus.emAtendimento,
        )
        .length;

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
        ref.invalidate(_dashboardPsicoSessoesProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          _HomeHeader(
            usuario: usuario,
            onPrimaryAction: () => context.push('/admin/denuncias'),
          ),
          const SizedBox(height: 16),
          if (planoVencido) ...[
            _AlertBanner(
              icon: Icons.warning_amber_rounded,
              color: Theme.of(context).colorScheme.errorContainer,
              iconColor: Theme.of(context).colorScheme.error,
              title: 'Assinatura vencida',
              message:
                  'Renove seu plano para continuar registrando denúncias, apoio psicológico e relatórios.',
              actionLabel: usuario?.podeAdministrarTenant == true ? 'Renovar plano' : null,
              onAction: usuario?.podeAdministrarTenant == true
                  ? () => context.push('/admin/assinatura')
                  : null,
            ),
            const SizedBox(height: 12),
          ],
          if (trialBanner) ...[
            _AlertBanner(
              icon: Icons.schedule_outlined,
              color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.55),
              iconColor: Theme.of(context).colorScheme.primary,
              title: 'Período de teste ativo',
              message: _trialDaysMessage(usuario),
              actionLabel: usuario.podeAdministrarTenant ? 'Ver planos' : null,
              onAction:
                  usuario.podeAdministrarTenant ? () => context.push('/admin/assinatura') : null,
            ),
            const SizedBox(height: 12),
          ],
          _QuickStatsStrip(
            abertas: quickAbertas,
            emAnalise: quickEmAnalise,
            concluidas: quickConcluidas,
            psicoAtivas: psicoAtivas,
            planoLabel: _planStatusLabel(usuario),
          ),
          const SizedBox(height: 20),
          Text(
            'Acesso rápido',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          _QuickActionsGrid(
            usuario: usuario,
            onCanalPublico: usuario == null || usuario.empresaId.isEmpty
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
          ),
          const SizedBox(height: 20),
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              initiallyExpanded: false,
              tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              title: Text(
                'Métricas e compliance',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                agActive != null
                    ? 'Totais agregados do período selecionado'
                    : 'Baseado na amostra recente (até $kDashboardDenunciasSampleCap registros)',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              children: [
                Text(
                  'Gerencie denúncias, acompanhe casos e mantenha sua empresa em conformidade.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 12),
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
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Text(
                'Denúncias recentes',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => context.push('/admin/denuncias'),
                child: const Text('Ver todas'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (recent.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  children: [
                    Icon(
                      Icons.inbox_outlined,
                      size: 48,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Nenhuma denúncia por aqui ainda',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Compartilhe o canal público com sua equipe ou abra o formulário de teste.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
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

  static String _trialDaysMessage(UsuarioAdmin usuario) {
    final fim = usuario.trialFim;
    if (fim == null) {
      return 'Escolha um plano em Assinatura para manter o acesso após o teste.';
    }
    final dias = fim.difference(DateTime.now()).inDays;
    final quando = formatDateTimePt(fim);
    if (dias <= 0) {
      return 'Seu teste termina hoje ($quando). Ative um plano para continuar usando o sistema.';
    }
    return 'Faltam $dias dia(s) de teste (até $quando). Depois disso, ative um plano pago.';
  }

  static String _planStatusLabel(UsuarioAdmin? usuario) {
    if (usuario == null) return 'Plano';
    final st = (usuario.assinaturaStatus ?? '').trim().toLowerCase();
    final plano = (usuario.planoContrato ?? 'free').trim().toLowerCase();
    if (st == 'vencida') return 'Vencido';
    if (st == 'em_trial' && usuario.trialFim != null) {
      final d = usuario.trialFim!.difference(DateTime.now()).inDays;
      return d > 0 ? 'Teste · $d d' : 'Teste';
    }
    if (st == 'ativa') return 'Ativo · ${_planoCurto(plano)}';
    if (st == 'gratuito') return 'Gratuito';
    if (plano == 'pendente_escolha' || st == 'pendente_escolha') return 'Escolher plano';
    return _planoCurto(plano);
  }

  static String _planoCurto(String plano) {
    switch (plano) {
      case 'mensal':
        return 'Mensal';
      case 'trimestral':
        return 'Trimestral';
      case 'anual':
        return 'Anual';
      case 'free':
        return 'Free';
      default:
        return plano.isEmpty ? 'Plano' : plano;
    }
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.usuario,
    required this.onPrimaryAction,
  });

  final UsuarioAdmin? usuario;
  final VoidCallback onPrimaryAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nome = usuario?.nome.trim() ?? '';
    final primeiro = nome.isEmpty ? '' : nome.split(RegExp(r'\s+')).first;
    final h = DateTime.now().hour;
    final saudacao = h < 12
        ? 'Bom dia'
        : h < 18
            ? 'Boa tarde'
            : 'Boa noite';
    final linhaSaudacao = primeiro.isEmpty ? saudacao : '$saudacao, $primeiro';

    return Card(
      elevation: 0,
      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 640;
            final textCol = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MasterPalm CIPA',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  linhaSaudacao,
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  'Gerencie denúncias, acompanhe casos e mantenha sua empresa em conformidade.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _PlanChip(label: _AdminDashboardScreenState._planStatusLabel(usuario)),
                    if (usuario != null && !usuario!.ativo)
                      const _PlanChip(label: 'Usuário inativo', warning: true),
                  ],
                ),
              ],
            );
            final action = FilledButton.icon(
              onPressed: onPrimaryAction,
              icon: const Icon(Icons.list_alt_rounded),
              label: const Text('Ver denúncias'),
            );
            if (!wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [textCol, const SizedBox(height: 16), action],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: textCol),
                const SizedBox(width: 16),
                action,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PlanChip extends StatelessWidget {
  const _PlanChip({required this.label, this.warning = false});

  final String label;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: warning
            ? theme.colorScheme.errorContainer
            : theme.colorScheme.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _AlertBanner extends StatelessWidget {
  const _AlertBanner({
    required this.icon,
    required this.color,
    required this.iconColor,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final Color color;
  final Color iconColor;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(message, style: Theme.of(context).textTheme.bodyMedium),
                  if (actionLabel != null && onAction != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(onPressed: onAction, child: Text(actionLabel!)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickStatsStrip extends StatelessWidget {
  const _QuickStatsStrip({
    required this.abertas,
    required this.emAnalise,
    required this.concluidas,
    required this.psicoAtivas,
    required this.planoLabel,
  });

  final int abertas;
  final int emAnalise;
  final int concluidas;
  final int psicoAtivas;
  final String planoLabel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 900 ? 5 : c.maxWidth >= 520 ? 3 : 2;
        final stats = [
          _StatItem(Icons.mark_email_unread_outlined, 'Novas', abertas, null),
          _StatItem(Icons.manage_search_outlined, 'Em análise', emAnalise, null),
          _StatItem(Icons.task_alt_outlined, 'Concluídas', concluidas, null),
          _StatItem(Icons.psychology_outlined, 'Apoio ativo', psicoAtivas, null),
          _StatItem(Icons.verified_outlined, 'Plano', 0, planoLabel),
        ];
        return GridView.count(
          crossAxisCount: cols,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: cols >= 5 ? 1.35 : 1.15,
          children: stats.map((s) => _StatCard(item: s)).toList(),
        );
      },
    );
  }
}

class _StatItem {
  const _StatItem(this.icon, this.label, this.count, this.textOverride);

  final IconData icon;
  final String label;
  final int count;
  final String? textOverride;
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.item});

  final _StatItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(item.icon, size: 22, color: theme.colorScheme.primary),
            const Spacer(),
            Text(
              item.textOverride ?? '${item.count}',
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              item.label,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionsGrid extends StatelessWidget {
  const _QuickActionsGrid({
    required this.usuario,
    required this.onCanalPublico,
  });

  final UsuarioAdmin? usuario;
  final Future<void> Function()? onCanalPublico;

  @override
  Widget build(BuildContext context) {
    final actions = <_ActionTile>[
      _ActionTile(
        icon: Icons.qr_code_2_outlined,
        title: 'Canal público',
        subtitle: 'Link e formulário para colaboradores',
        onTap: onCanalPublico == null ? null : () => onCanalPublico!(),
        primary: true,
      ),
      _ActionTile(
        icon: Icons.list_alt_rounded,
        title: 'Denúncias',
        subtitle: 'Lista e detalhes dos casos',
        onTap: () => context.push('/admin/denuncias'),
      ),
      _ActionTile(
        icon: Icons.psychology_outlined,
        title: 'Apoio psicológico',
        subtitle: 'Sessões anônimas da equipe',
        onTap: () => context.push('/admin/apoio-psico'),
      ),
      _ActionTile(
        icon: Icons.assessment_outlined,
        title: 'Relatórios',
        subtitle: 'Compliance e visão executiva',
        onTap: () => context.push('/admin/relatorio-consolidado'),
      ),
      if (usuario?.podeAdministrarTenant == true)
        _ActionTile(
          icon: Icons.workspace_premium_outlined,
          title: 'Assinatura',
          subtitle: 'Plano, cobrança e filiais',
          onTap: () => context.push('/admin/assinatura'),
        ),
      _ActionTile(
        icon: Icons.settings_outlined,
        title: 'Configurações',
        subtitle: 'Empresa, integrações e equipe',
        onTap: () => context.push('/admin/configuracao'),
      ),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 900 ? 3 : c.maxWidth >= 560 ? 2 : 1;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: cols == 1 ? 2.6 : 1.45,
          ),
          itemCount: actions.length,
          itemBuilder: (_, i) => _ActionCard(tile: actions[i]),
        );
      },
    );
  }
}

class _ActionTile {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool primary;
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({required this.tile});

  final _ActionTile tile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = tile.onTap != null;
    return Card(
      clipBehavior: Clip.antiAlias,
      color: tile.primary
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.4)
          : null,
      child: InkWell(
        onTap: tile.onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.12),
                child: Icon(
                  tile.icon,
                  color: enabled ? theme.colorScheme.primary : theme.colorScheme.outline,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      tile.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: enabled ? null : theme.colorScheme.outline,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tile.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: enabled ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

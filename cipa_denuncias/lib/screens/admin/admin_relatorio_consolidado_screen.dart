import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/compliance/compliance_aggregated_period.dart';
import '../../core/compliance/compliance_dashboard_metrics.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/file_download.dart';
import '../../models/denuncia.dart';
import '../../models/enums.dart';
import '../../models/usuario_admin.dart';
import '../../providers/providers.dart';
import '../../services/denuncia_export_service.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/loading_view.dart';
import '../../widgets/common/user_facing_async_error.dart';

/// Relatório executivo consolidado por período — mesma base metodológica do painel P1a.
class AdminRelatorioConsolidadoScreen extends ConsumerStatefulWidget {
  const AdminRelatorioConsolidadoScreen({super.key});

  @override
  ConsumerState<AdminRelatorioConsolidadoScreen> createState() => _AdminRelatorioConsolidadoScreenState();
}

class _AdminRelatorioConsolidadoScreenState extends ConsumerState<AdminRelatorioConsolidadoScreen> {
  DashboardPeriodFilter _periodo = DashboardPeriodFilter.dias30;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(denunciasDashboardSampleProvider);
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;
    final empresa = ref.watch(empresaAdminStreamProvider).valueOrNull;
    final aggWin = ref.watch(complianceAggregatedWindowsProvider(_periodo));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Relatório consolidado'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/dashboard'),
        ),
      ),
      drawer: AdminDrawer(usuario: usuario),
      body: async.when(
        data: (list) =>
            _buildBody(context, list, usuario, empresa?.nomeExibicaoPublico ?? empresa?.nome, aggWin),
        loading: () => const LoadingView(message: 'Carregando amostra…'),
        error: (e, _) => UserFacingAsyncError(
          error: e,
          title: 'Relatório indisponível',
          onRetry: () {
            ref.invalidate(denunciasDashboardSampleProvider);
            ref.invalidate(complianceAggregatedWindowsProvider(_periodo));
          },
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    List<Denuncia> list,
    UsuarioAdmin? usuario,
    String? nomeEmpresa,
    AsyncValue<ComplianceAggregatedWindows> aggWinAsync,
  ) {
    final now = DateTime.now();
    final w = ComplianceDashboardMetrics.windowForFilter(_periodo, now);
    final cohort = ComplianceDashboardMetrics.cohortCreatedInWindow(list, w);

    final win = aggWinAsync.valueOrNull;
    final agg = win?.current;

    final useAgg = agg != null &&
        w != null &&
        ComplianceAggregatedPeriod.shouldPreferAggregated(agg: agg, sample: list, window: w);

    final agActive = useAgg ? agg : null;

    final abertas = agActive?.countAbertas() ??
        cohort.where((d) => d.status.isAbertaCompliance).length;
    final conclRes = agActive?.countConclRes() ??
        cohort
            .where((d) => d.status == StatusDenuncia.concluida || d.status == StatusDenuncia.resolvida)
            .length;
    final arquiv = agActive?.countArquivadas() ??
        cohort.where((d) => d.status == StatusDenuncia.arquivada).length;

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

    final baseN = agActive?.cohortTotalCriadas ?? cohort.length;

    final periodoLabel = w == null
        ? 'Amostra carregada sem recorte por data (opção “Todas”) — até $kDashboardDenunciasSampleCap registros mais recentes.'
        : agActive != null
            ? 'Fonte: agregação diária (America/São Paulo), alinhada ao painel quando confiável.'
            : 'Coorte: data de criação entre ${formatDateTimePt(w.start)} e ${formatDateTimePt(w.end)}.';

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(denunciasDashboardSampleProvider);
        ref.invalidate(complianceAggregatedWindowsProvider(_periodo));
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Relatório executivo',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'Consolidação por período para diretoria, compliance e auditoria. Mesma metodologia do painel (P1a).',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          if (nomeEmpresa != null && nomeEmpresa.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Empresa: ${nomeEmpresa.trim()}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'Período',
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
          const SizedBox(height: 8),
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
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
                          ? 'Critério: totais do período preferem agregação diária (backend) quando confiável; estado ATUAL por dimensão. '
                              'Lista carregada continua limitada a $kDashboardDenunciasSampleCap para o export auxiliar.'
                          : 'Critério: denúncias com createdAt no recorte; totais de status/prioridade/categoria são o estado ATUAL de cada registro. '
                              'Fonte limitada a $kDashboardDenunciasSampleCap denúncias mais recentes (igual ao painel).',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35),
                    ),
                  ),
                ],
              ),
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
                    'Resumo executivo',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Base: $baseN denúncia(s) na coorte do período (${agActive != null ? 'agregado' : 'amostra'}).',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  _kv(context, 'Total na coorte', '${cohort.length}'),
                  _kv(context, 'Abertas (status atual)', '$abertas'),
                  _kv(context, 'Concluídas / resolvidas', '$conclRes'),
                  _kv(context, 'Arquivadas', '$arquiv'),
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
                    'Distribuição',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  Text('Por status', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  ..._nonZeroRows(context, byStatus.map((k, v) => MapEntry(k.labelPt, v))),
                  const SizedBox(height: 12),
                  Text('Por prioridade', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  ..._nonZeroRows(context, byPri.map((k, v) => MapEntry(k.labelPt, v))),
                  const SizedBox(height: 12),
                  Text('Por categoria', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  ..._nonZeroRows(context, byCat.map((k, v) => MapEntry(k.labelPt, v))),
                  const SizedBox(height: 12),
                  Text('Por unidade / filial', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  ..._sortedUnRows(context, byUn),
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
                    'Base: mapa etapasStatusEm. Casos sem etapas não entram na média.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  _dur(context, 'Até 1ª triagem / análise / investigação', dur.mediaAtePrimeiraAnalise, dur.nPrimeiraAnalise),
                  const SizedBox(height: 10),
                  _dur(context, 'Até conclusão (concluída ou resolvida)', dur.mediaAteConclusao, dur.nConclusao),
                  const SizedBox(height: 10),
                  _dur(context, 'Até arquivamento', dur.mediaAteArquivamento, dur.nArquivamento),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () async {
              final nome = nomeEmpresa;
              final csv = DenunciaExportService.csvRelatorioExecutivoConsolidado(
                list: list,
                periodo: _periodo,
                geradoEm: DateTime.now(),
                nomeEmpresa: nome,
                empresaId: usuario?.empresaId,
                aggregatedWindows: ref.read(complianceAggregatedWindowsProvider(_periodo)).valueOrNull,
              );
              final fn = 'relatorio_executivo_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.csv';
              await downloadTextFile(fn, csv);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('CSV salvo: $fn')),
              );
            },
            icon: const Icon(Icons.table_chart_outlined),
            label: const Text('Exportar CSV consolidado'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () async {
              final nome = nomeEmpresa;
              final bytes = DenunciaExportService.bytesRelatorioExecutivoConsolidadoXlsx(
                list: list,
                periodo: _periodo,
                geradoEm: DateTime.now(),
                nomeEmpresa: nome,
                empresaId: usuario?.empresaId,
                aggregatedWindows: ref.read(complianceAggregatedWindowsProvider(_periodo)).valueOrNull,
              );
              final fn = 'relatorio_executivo_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.xlsx';
              await downloadBinaryFile(
                fn,
                bytes,
                mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
              );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Excel salvo: $fn')),
              );
            },
            icon: const Icon(Icons.table_view_outlined),
            label: const Text('Exportar Excel (executivo)'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () async {
              final nome = nomeEmpresa;
              final bytes = await DenunciaExportService.bytesRelatorioExecutivoConsolidadoPdf(
                list: list,
                periodo: _periodo,
                geradoEm: DateTime.now(),
                nomeEmpresa: nome,
                empresaId: usuario?.empresaId,
                aggregatedWindows: ref.read(complianceAggregatedWindowsProvider(_periodo)).valueOrNull,
              );
              final fn = 'relatorio_executivo_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.pdf';
              await downloadBinaryFile(fn, bytes, mimeType: 'application/pdf');
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('PDF salvo: $fn')),
              );
            },
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Exportar PDF (executivo)'),
          ),
        ],
      ),
    );
  }

  Widget _kv(BuildContext context, String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(k, style: Theme.of(context).textTheme.bodyMedium)),
          Text(v, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  List<Widget> _nonZeroRows(BuildContext context, Map<String, int> m) {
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

  List<Widget> _sortedUnRows(BuildContext context, Map<String, int> m) {
    final entries = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    if (entries.every((e) => e.value == 0)) {
      return [
        Text('Sem dados.', style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 13)),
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

  Widget _dur(BuildContext context, String label, Duration? mean, int n) {
    final text = ComplianceDashboardMetrics.formatDurationPt(mean, sampleSize: n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 2),
        Text(
          n == 0 ? 'Dados insuficientes' : text,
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

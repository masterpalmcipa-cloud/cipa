import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/compliance/compliance_aggregated_period.dart';
import '../core/compliance/compliance_dashboard_metrics.dart';
import '../core/utils/date_utils.dart';
import '../models/denuncia.dart';
import '../models/denuncia_historico.dart';
import '../models/denuncia_nota_interna.dart';
import '../models/enums.dart';

/// Exportação no cliente (admin autenticado; dados já limitados ao tenant no app).
class DenunciaExportService {
  static final _df = DateFormat('dd/MM/yyyy HH:mm');

  static String csvLista(Iterable<Denuncia> items) {
    final rows = <List<String>>[
      [
        'protocolo',
        'criada_em',
        'status',
        'prioridade',
        'categoria',
        'tipo',
        'unidade',
        'local',
        'responsavel',
        'risco_compliance',
        'decisao_final',
        'parecer_final',
        'tipo_decisao_colegiado',
        'participantes_comite',
        'motivo_encerramento',
        'resumo_mensagem',
      ],
    ];
    for (final d in items) {
      final resumo = d.mensagem.length > 200 ? '${d.mensagem.substring(0, 197)}...' : d.mensagem;
      final partStr = d.participantesComite.map((p) => p.nome.isNotEmpty ? p.nome : p.uid).join('; ');
      rows.add([
        d.protocolo,
        formatDateTimePt(d.createdAt),
        d.status.labelPt,
        d.prioridade.labelPt,
        d.categoria.labelPt,
        d.tipo == TipoDenuncia.anonima ? 'anonima' : 'identificada',
        d.unidadeNome ?? '',
        d.local ?? '',
        d.responsavelAtribuicao ?? '',
        d.complianceRisco != null && d.complianceRisco!.isNotEmpty
            ? ClassificacaoRiscoCompliance.fromString(d.complianceRisco).labelPt
            : '',
        (d.decisaoFinal ?? '').replaceAll('\n', ' '),
        (d.parecerFinal ?? '').replaceAll('\n', ' '),
        d.tipoDecisaoColegiado != null && d.tipoDecisaoColegiado!.isNotEmpty
            ? TipoDecisaoColegiado.fromString(d.tipoDecisaoColegiado).labelPt
            : '',
        partStr.replaceAll('\n', ' '),
        (d.motivoEncerramento ?? '').replaceAll('\n', ' '),
        resumo.replaceAll('\n', ' '),
      ]);
    }
    return const ListToCsvConverter().convert(rows);
  }

  /// CSV executivo por período — mesma lógica do painel P1a ([ComplianceDashboardMetrics] + amostra limitada).
  static String csvRelatorioExecutivoConsolidado({
    required List<Denuncia> list,
    required DashboardPeriodFilter periodo,
    required DateTime geradoEm,
    String? nomeEmpresa,
    String? empresaId,
    ComplianceAggregatedWindows? aggregatedWindows,
  }) {
    final w = ComplianceDashboardMetrics.windowForFilter(periodo, geradoEm);
    final cohort = ComplianceDashboardMetrics.cohortCreatedInWindow(list, w);
    final wPrev = ComplianceDashboardMetrics.previousWindow(periodo, geradoEm);
    final cohortPrev =
        wPrev != null ? ComplianceDashboardMetrics.cohortCreatedInWindow(list, wPrev) : <Denuncia>[];

    final agg = aggregatedWindows?.current;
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
    final unidadeOrdenadas = byUn.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    final coorteN = agActive?.cohortTotalCriadas ?? cohort.length;

    final rows = <List<String>>[
      ['MasterPalm CIPA — relatório executivo consolidado'],
      ['versao_relatorio', '1'],
      ['gerado_em', formatDateTimePt(geradoEm)],
      if (nomeEmpresa != null && nomeEmpresa.trim().isNotEmpty) ['empresa_nome', nomeEmpresa.trim()],
      if (empresaId != null && empresaId.trim().isNotEmpty) ['tenant_empresa_id', empresaId.trim()],
      ['filtro_periodo_ui', periodo.labelPt],
      if (w != null) ...[
        ['janela_criacao_inicio', formatDateTimePt(w.start)],
        ['janela_criacao_fim', formatDateTimePt(w.end)],
      ] else
        ['janela_criacao', 'amostra completa carregada (sem recorte por data — opção “Todas”)'],
      [
        'criterio_coorte',
        'Denúncias com data de criação (createdAt) dentro do recorte. Status, prioridade e demais campos refletem o estado ATUAL de cada registro na data/hora de geração.',
      ],
      [
        'limite_amostra',
        agActive != null
            ? 'Fonte métricas: agregação diária (America/Sao Paulo) mantida por Cloud Functions. Amostra ainda limitada a $kDashboardDenunciasSampleCap para consistência de exportação auxiliar.'
            : 'Fonte: até $kDashboardDenunciasSampleCap denúncias mais recentes por tenant (igual ao painel P1a). Em alto volume, o relatório pode não cobrir todo o universo do período.',
      ],
      ['fonte_metricas_resumo', agActive != null ? 'agregado_diario' : 'amostra_limitada'],
      ['n_registros_amostra_carregada', '${list.where((d) => d.createdAt != null).length}'],
      ['n_denuncias_na_coorte_periodo', '$coorteN'],
      ['', ''],
      ['--- RESUMO EXECUTIVO ---', ''],
      ['total_denuncias_na_coorte', '$coorteN'],
      ['abertas_status_atual', '$abertas'],
      ['concluidas_ou_resolvidas_status_atual', '$conclRes'],
      ['arquivadas_status_atual', '$arquiv'],
      if (wPrev != null)
        [
          'nota_periodo_anterior_amostra',
          'Janela anterior equivalente: ${cohortPrev.length} denúncia(s) na coorte (para leitura comparativa no painel; tendência depende da amostra).',
        ],
      ['', ''],
      ['--- DISTRIBUICAO_POR_STATUS ---', ''],
      ['status', 'quantidade'],
      ...StatusDenuncia.values.map((s) => [s.labelPt, '${byStatus[s] ?? 0}']),
      ['', ''],
      ['--- DISTRIBUICAO_POR_PRIORIDADE ---', ''],
      ['prioridade', 'quantidade'],
      ...PrioridadeDenuncia.values.map((p) => [p.labelPt, '${byPri[p] ?? 0}']),
      ['', ''],
      ['--- DISTRIBUICAO_POR_CATEGORIA ---', ''],
      ['categoria', 'quantidade'],
      ...CategoriaDenuncia.values.map((c) => [c.labelPt, '${byCat[c] ?? 0}']),
      ['', ''],
      ['--- DISTRIBUICAO_POR_UNIDADE_OU_SETOR ---', ''],
      ['unidade_ou_rotulo', 'quantidade'],
      ...unidadeOrdenadas.map((e) => [e.key, '${e.value}']),
      ['', ''],
      ['--- TEMPOS_MEDIOS_ETAPAS ---', ''],
      ['indicador', 'valor_medio', 'n_casos_com_base'],
      [
        'ate_primeira_triagem_analise_ou_investigacao',
        ComplianceDashboardMetrics.formatDurationPt(dur.mediaAtePrimeiraAnalise, sampleSize: dur.nPrimeiraAnalise),
        '${dur.nPrimeiraAnalise}',
      ],
      [
        'ate_conclusao_resolvida_ou_concluida',
        ComplianceDashboardMetrics.formatDurationPt(dur.mediaAteConclusao, sampleSize: dur.nConclusao),
        '${dur.nConclusao}',
      ],
      [
        'ate_arquivamento',
        ComplianceDashboardMetrics.formatDurationPt(dur.mediaAteArquivamento, sampleSize: dur.nArquivamento),
        '${dur.nArquivamento}',
      ],
      [
        'nota_tempos',
        'Usa etapasStatusEm quando existir. Denúncias sem histórico de etapas não entram nas médias.',
        '',
      ],
    ];

    return const ListToCsvConverter().convert(rows);
  }

  static Future<Uint8List> pdfDenunciaIndividual({
    required Denuncia d,
    required List<DenunciaHistorico> historico,
    List<DenunciaNotaInterna> notasInternas = const [],
    String? nomeEmpresa,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (context) => [
          pw.Header(level: 0, child: pw.Text('Denúncia — ${d.protocolo}')),
          if (nomeEmpresa != null && nomeEmpresa.isNotEmpty)
            pw.Text('Empresa: $nomeEmpresa', style: pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 8),
          pw.Text('Registrada: ${formatDateTimePt(d.createdAt)}'),
          pw.Text('Status: ${d.status.labelPt} · Prioridade: ${d.prioridade.labelPt}'),
          if (d.responsavelAtribuicao != null && d.responsavelAtribuicao!.trim().isNotEmpty)
            pw.Text('Responsável (caso): ${d.responsavelAtribuicao}'),
          if (d.complianceRisco != null && d.complianceRisco!.isNotEmpty)
            pw.Text(
              'Risco: ${ClassificacaoRiscoCompliance.fromString(d.complianceRisco).labelPt}',
            ),
          if (d.parecerFinal != null && d.parecerFinal!.trim().isNotEmpty)
            pw.Text('Parecer final: ${d.parecerFinal}'),
          if (d.tipoDecisaoColegiado != null && d.tipoDecisaoColegiado!.trim().isNotEmpty)
            pw.Text(
              'Decisão (tipo): ${TipoDecisaoColegiado.fromString(d.tipoDecisaoColegiado).labelPt}',
            ),
          if (d.decisaoFinal != null && d.decisaoFinal!.trim().isNotEmpty)
            pw.Text('Complemento da decisão: ${d.decisaoFinal}'),
          if (d.participantesComite.isNotEmpty)
            pw.Text(
              'Participantes: ${d.participantesComite.map((p) => p.nome.isNotEmpty ? p.nome : p.uid).join(', ')}',
            ),
          if (d.decisaoEm != null)
            pw.Text('Data da decisão (formalização): ${formatDateTimePt(d.decisaoEm)}'),
          if (d.decididoPor != null && d.decididoPor!.trim().isNotEmpty)
            pw.Text(
              'Registrado por: ${(d.decididoPorNome != null && d.decididoPorNome!.trim().isNotEmpty) ? d.decididoPorNome! : d.decididoPor!}',
            ),
          if (d.motivoEncerramento != null && d.motivoEncerramento!.trim().isNotEmpty)
            pw.Text('Motivo encerramento: ${d.motivoEncerramento}'),
          if (d.unidadeNome != null && d.unidadeNome!.isNotEmpty)
            pw.Text('Unidade: ${d.unidadeNome}'),
          if (d.local != null && d.local!.isNotEmpty) pw.Text('Local/setor: ${d.local}'),
          pw.Divider(),
          pw.Text('Descrição', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.Text(d.mensagem),
          pw.SizedBox(height: 16),
          pw.Text('Histórico de tratamento', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          ...historico.map(
            (h) => pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Text(
                '${_df.format(h.createdAt ?? DateTime.now())} — ${_labelTipo(h)} — ${h.observacao ?? h.novoStatus}',
                style: const pw.TextStyle(fontSize: 9),
              ),
            ),
          ),
          if (notasInternas.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('Notas internas (referência)', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            ...notasInternas.map(
              (n) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Text(
                  '${_df.format(n.createdAt ?? DateTime.now())}: ${n.texto}',
                  style: const pw.TextStyle(fontSize: 8),
                ),
              ),
            ),
          ],
        ],
      ),
    );
    return doc.save();
  }

  static String _labelTipo(DenunciaHistorico h) {
    switch (h.tipoEvento) {
      case HistoricoDenunciaTipo.andamento:
        return 'Andamento';
      case HistoricoDenunciaTipo.mudancaPrioridade:
        return 'Prioridade';
      case HistoricoDenunciaTipo.mudancaStatus:
        return 'Status';
      case HistoricoDenunciaTipo.mudancaGovernanca:
        return 'Governança';
    }
  }
}

class ListToCsvConverter {
  const ListToCsvConverter();

  String convert(List<List<String>> rows) {
    return rows.map((r) => r.map(_esc).join(',')).join('\n');
  }

  String _esc(String cell) {
    if (cell.contains(',') || cell.contains('"') || cell.contains('\n')) {
      return '"${cell.replaceAll('"', '""')}"';
    }
    return cell;
  }
}

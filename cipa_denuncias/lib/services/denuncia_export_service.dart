import 'dart:typed_data';

import 'package:excel/excel.dart';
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
  /// Delega a [RelatorioExecutivoConsolidadoBundle.snapshot] (um snapshot por chamada).
  static String csvRelatorioExecutivoConsolidado({
    required List<Denuncia> list,
    required DashboardPeriodFilter periodo,
    required DateTime geradoEm,
    String? nomeEmpresa,
    String? empresaId,
    ComplianceAggregatedWindows? aggregatedWindows,
  }) =>
      RelatorioExecutivoConsolidadoBundle.snapshot(
        list: list,
        periodo: periodo,
        geradoEm: geradoEm,
        nomeEmpresa: nomeEmpresa,
        empresaId: empresaId,
        aggregatedWindows: aggregatedWindows,
      ).csv;

  /// Relatório executivo em `.xlsx` (leitura humana no Excel; acentuação nativa UTF-8).
  /// Mesmo snapshot que [csvRelatorioExecutivoConsolidado] por chamada a [RelatorioExecutivoConsolidadoBundle.snapshot].
  static Uint8List bytesRelatorioExecutivoConsolidadoXlsx({
    required List<Denuncia> list,
    required DashboardPeriodFilter periodo,
    required DateTime geradoEm,
    String? nomeEmpresa,
    String? empresaId,
    ComplianceAggregatedWindows? aggregatedWindows,
  }) =>
      RelatorioExecutivoConsolidadoBundle.snapshot(
        list: list,
        periodo: periodo,
        geradoEm: geradoEm,
        nomeEmpresa: nomeEmpresa,
        empresaId: empresaId,
        aggregatedWindows: aggregatedWindows,
      ).xlsxBytes;

  /// PDF executivo — mesmo snapshot que CSV/XLSX por chamada a [RelatorioExecutivoConsolidadoBundle.snapshot].
  static Future<Uint8List> bytesRelatorioExecutivoConsolidadoPdf({
    required List<Denuncia> list,
    required DashboardPeriodFilter periodo,
    required DateTime geradoEm,
    String? nomeEmpresa,
    String? empresaId,
    ComplianceAggregatedWindows? aggregatedWindows,
  }) =>
      RelatorioExecutivoConsolidadoBundle.snapshot(
        list: list,
        periodo: periodo,
        geradoEm: geradoEm,
        nomeEmpresa: nomeEmpresa,
        empresaId: empresaId,
        aggregatedWindows: aggregatedWindows,
      ).toPdfBytes();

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

class _RelatorioExecutivoConsolidadoDados {
  _RelatorioExecutivoConsolidadoDados({
    required this.geradoEm,
    required this.periodo,
    required this.nomeEmpresa,
    required this.empresaId,
    required this.w,
    required this.wPrev,
    required this.cohortPrevLength,
    required this.agActive,
    required this.listSampleCount,
    required this.coorteN,
    required this.abertas,
    required this.conclRes,
    required this.arquiv,
    required this.byStatus,
    required this.byPri,
    required this.byCat,
    required this.unidadeOrdenadas,
    required this.dur,
  });

  final DateTime geradoEm;
  final DashboardPeriodFilter periodo;
  final String? nomeEmpresa;
  final String? empresaId;
  final ({DateTime start, DateTime end})? w;
  final ({DateTime start, DateTime end})? wPrev;
  final int cohortPrevLength;
  final ComplianceAggregatedPeriod? agActive;
  final int listSampleCount;
  final int coorteN;
  final int abertas;
  final int conclRes;
  final int arquiv;
  final Map<StatusDenuncia, int> byStatus;
  final Map<PrioridadeDenuncia, int> byPri;
  final Map<CategoriaDenuncia, int> byCat;
  final List<MapEntry<String, int>> unidadeOrdenadas;
  final ({
    Duration? mediaAtePrimeiraAnalise,
    int nPrimeiraAnalise,
    Duration? mediaAteConclusao,
    int nConclusao,
    Duration? mediaAteArquivamento,
    int nArquivamento,
  }) dur;
}

/// Snapshot único do relatório executivo: [csv], [xlsxBytes] e [pdfBytes] derivam do mesmo [_RelatorioExecutivoConsolidadoDados]
/// sem novo cálculo (adequado quando se deseja garantir números idênticos entre formatos na mesma exportação).
class RelatorioExecutivoConsolidadoBundle {
  RelatorioExecutivoConsolidadoBundle._(this._d);
  final _RelatorioExecutivoConsolidadoDados _d;

  factory RelatorioExecutivoConsolidadoBundle.snapshot({
    required List<Denuncia> list,
    required DashboardPeriodFilter periodo,
    required DateTime geradoEm,
    String? nomeEmpresa,
    String? empresaId,
    ComplianceAggregatedWindows? aggregatedWindows,
  }) =>
      RelatorioExecutivoConsolidadoBundle._(
        _dadosRelatorioExecutivoConsolidado(
          list: list,
          periodo: periodo,
          geradoEm: geradoEm,
          nomeEmpresa: nomeEmpresa,
          empresaId: empresaId,
          aggregatedWindows: aggregatedWindows,
        ),
      );

  String get csv =>
      const ListToCsvConverter().convert(_csvRowsRelatorioExecutivoConsolidado(_d));

  Uint8List get xlsxBytes {
    final encoded = _buildWorkbookRelatorioExecutivoConsolidado(_d).encode();
    if (encoded == null) {
      throw StateError('Falha ao gerar XLSX (encode retornou null).');
    }
    return Uint8List.fromList(encoded);
  }

  /// PDF assíncrono (API do pacote `pdf`); mesmo snapshot que [csv] / [xlsxBytes].
  Future<Uint8List> toPdfBytes() => _buildPdfRelatorioExecutivoConsolidado(_d);
}

_RelatorioExecutivoConsolidadoDados _dadosRelatorioExecutivoConsolidado({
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

  return _RelatorioExecutivoConsolidadoDados(
    geradoEm: geradoEm,
    periodo: periodo,
    nomeEmpresa: nomeEmpresa != null && nomeEmpresa.trim().isNotEmpty ? nomeEmpresa.trim() : null,
    empresaId: empresaId != null && empresaId.trim().isNotEmpty ? empresaId.trim() : null,
    w: w,
    wPrev: wPrev,
    cohortPrevLength: cohortPrev.length,
    agActive: agActive,
    listSampleCount: list.where((d) => d.createdAt != null).length,
    coorteN: coorteN,
    abertas: abertas,
    conclRes: conclRes,
    arquiv: arquiv,
    byStatus: byStatus,
    byPri: byPri,
    byCat: byCat,
    unidadeOrdenadas: unidadeOrdenadas,
    dur: dur,
  );
}

List<List<String>> _csvRowsRelatorioExecutivoConsolidado(_RelatorioExecutivoConsolidadoDados d) {
  final agActive = d.agActive;
  return [
    ['MasterPalm CIPA — relatório executivo consolidado'],
    ['versao_relatorio', '1'],
    ['gerado_em', formatDateTimePt(d.geradoEm)],
    if (d.nomeEmpresa != null) ['empresa_nome', d.nomeEmpresa!],
    if (d.empresaId != null) ['tenant_empresa_id', d.empresaId!],
    ['filtro_periodo_ui', d.periodo.labelPt],
    if (d.w != null) ...[
      ['janela_criacao_inicio', formatDateTimePt(d.w!.start)],
      ['janela_criacao_fim', formatDateTimePt(d.w!.end)],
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
    ['n_registros_amostra_carregada', '${d.listSampleCount}'],
    ['n_denuncias_na_coorte_periodo', '${d.coorteN}'],
    ['', ''],
    ['--- RESUMO EXECUTIVO ---', ''],
    ['total_denuncias_na_coorte', '${d.coorteN}'],
    ['abertas_status_atual', '${d.abertas}'],
    ['concluidas_ou_resolvidas_status_atual', '${d.conclRes}'],
    ['arquivadas_status_atual', '${d.arquiv}'],
    if (d.wPrev != null)
      [
        'nota_periodo_anterior_amostra',
        'Janela anterior equivalente: ${d.cohortPrevLength} denúncia(s) na coorte (para leitura comparativa no painel; tendência depende da amostra).',
      ],
    ['', ''],
    ['--- DISTRIBUICAO_POR_STATUS ---', ''],
    ['status', 'quantidade'],
    ...StatusDenuncia.values.map((s) => [s.labelPt, '${d.byStatus[s] ?? 0}']),
    ['', ''],
    ['--- DISTRIBUICAO_POR_PRIORIDADE ---', ''],
    ['prioridade', 'quantidade'],
    ...PrioridadeDenuncia.values.map((p) => [p.labelPt, '${d.byPri[p] ?? 0}']),
    ['', ''],
    ['--- DISTRIBUICAO_POR_CATEGORIA ---', ''],
    ['categoria', 'quantidade'],
    ...CategoriaDenuncia.values.map((c) => [c.labelPt, '${d.byCat[c] ?? 0}']),
    ['', ''],
    ['--- DISTRIBUICAO_POR_UNIDADE_OU_SETOR ---', ''],
    ['unidade_ou_rotulo', 'quantidade'],
    ...d.unidadeOrdenadas.map((e) => [e.key, '${e.value}']),
    ['', ''],
    ['--- TEMPOS_MEDIOS_ETAPAS ---', ''],
    ['indicador', 'valor_medio', 'n_casos_com_base'],
    [
      'ate_primeira_triagem_analise_ou_investigacao',
      ComplianceDashboardMetrics.formatDurationPt(
        d.dur.mediaAtePrimeiraAnalise,
        sampleSize: d.dur.nPrimeiraAnalise,
      ),
      '${d.dur.nPrimeiraAnalise}',
    ],
    [
      'ate_conclusao_resolvida_ou_concluida',
      ComplianceDashboardMetrics.formatDurationPt(d.dur.mediaAteConclusao, sampleSize: d.dur.nConclusao),
      '${d.dur.nConclusao}',
    ],
    [
      'ate_arquivamento',
      ComplianceDashboardMetrics.formatDurationPt(
        d.dur.mediaAteArquivamento,
        sampleSize: d.dur.nArquivamento,
      ),
      '${d.dur.nArquivamento}',
    ],
    [
      'nota_tempos',
      'Usa etapasStatusEm quando existir. Denúncias sem histórico de etapas não entram nas médias.',
      '',
    ],
  ];
}

typedef _NarrativaRelatorioExecutivo = ({
  String fonte,
  String criterioCompleto,
  String limiteAmostra,
  String metodologiaCurtaPdf,
  String limiteCurtoPdf,
});

/// Textos narrativos alinhados entre XLSX/PDF (números vêm sempre do snapshot).
_NarrativaRelatorioExecutivo _narrativaRelatorioExecutivo(_RelatorioExecutivoConsolidadoDados d) {
  final ag = d.agActive;
  return (
    fonte: ag != null
        ? 'Agregação diária (America/São Paulo), quando confiável para o período.'
        : 'Amostra limitada (até $kDashboardDenunciasSampleCap denúncias mais recentes), alinhada ao painel P1a.',
    criterioCompleto:
        'Denúncias com data de criação (createdAt) dentro do recorte. Status, prioridade e demais campos refletem o estado atual de cada registro na data/hora de geração.',
    limiteAmostra: ag != null
        ? 'Fonte das métricas: agregação diária mantida por Cloud Functions. A lista exportada continua limitada a $kDashboardDenunciasSampleCap registros para consistência auxiliar.'
        : 'Em alto volume, o relatório pode não cobrir todo o universo do período; totais refletem a amostra sincronizada.',
    metodologiaCurtaPdf:
        'Coorte por data de criação no período; totais por status, prioridade e categoria refletem o estado atual à data/hora de geração. '
        'Tempos médios usam etapasStatusEm (casos sem histórico de etapas não entram nas médias).',
    limiteCurtoPdf: ag != null
        ? 'Totais do período via agregação quando aplicável; lista do app limitada a $kDashboardDenunciasSampleCap para o export auxiliar.'
        : 'Amostra limitada a $kDashboardDenunciasSampleCap denúncias; pode não cobrir todo o universo do período.',
  );
}

String _obsDurTemposMedios(int n) {
  if (n == 0) return 'Sem casos com etapa registrada para este indicador.';
  if (n < 2) return 'Indicativo (1 caso).';
  return '—';
}

Future<Uint8List> _buildPdfRelatorioExecutivoConsolidado(_RelatorioExecutivoConsolidadoDados d) async {
  final n = _narrativaRelatorioExecutivo(d);
  final doc = pw.Document(
    creator: 'MasterPalm CIPA',
    title: 'Relatório executivo consolidado',
  );

  pw.Widget kv(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 3),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 118,
              child: pw.Text(
                k,
                style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
              ),
            ),
            pw.Expanded(child: pw.Text(v, style: const pw.TextStyle(fontSize: 8))),
          ],
        ),
      );

  pw.Widget sec(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 10, bottom: 4),
        child: pw.Text(
          t,
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
        ),
      );

  pw.Widget tabela2(List<(String, String)> linhas, {bool header = false}) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
      columnWidths: {0: const pw.FlexColumnWidth(3.2), 1: const pw.FlexColumnWidth(1)},
      children: [
        if (header)
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.grey300),
            children: [
              _pdfPad(pw.Text('Item', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold))),
              _pdfPad(
                pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Text('Qtd.', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                ),
              ),
            ],
          ),
        for (final row in linhas)
          pw.TableRow(
            children: [
              _pdfPad(pw.Text(row.$1, style: const pw.TextStyle(fontSize: 8))),
              _pdfPad(
                pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Text(row.$2, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                ),
              ),
            ],
          ),
      ],
    );
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      footer: (ctx) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 6),
        child: pw.Text(
          'MasterPalm CIPA · Página ${ctx.pageNumber} de ${ctx.pagesCount}',
          style: pw.TextStyle(fontSize: 7, color: PdfColors.grey600),
        ),
      ),
      build: (ctx) => [
        pw.Text('MasterPalm CIPA', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
        pw.SizedBox(height: 4),
        pw.Text(
          'Relatório executivo consolidado',
          style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 10),
        if (d.nomeEmpresa != null) kv('Empresa', d.nomeEmpresa!),
        kv('Gerado em', formatDateTimePt(d.geradoEm)),
        kv('Período (filtro)', d.periodo.labelPt),
        if (d.w != null)
          kv('Janela de criação', '${formatDateTimePt(d.w!.start)} — ${formatDateTimePt(d.w!.end)}')
        else
          kv('Janela de criação', 'Sem recorte (opção “Todas”)'),
        kv('Fonte das métricas', n.fonte),
        pw.SizedBox(height: 6),
        sec('Observações metodológicas'),
        pw.Text(n.metodologiaCurtaPdf, style: const pw.TextStyle(fontSize: 8)),
        pw.SizedBox(height: 2),
        pw.Text(n.limiteCurtoPdf, style: pw.TextStyle(fontSize: 7.5, color: PdfColors.grey800)),
        sec('Resumo executivo'),
        tabela2([
          ('Total na coorte do período', '${d.coorteN}'),
          ('Abertas (status atual)', '${d.abertas}'),
          ('Concluídas ou resolvidas', '${d.conclRes}'),
          ('Arquivadas', '${d.arquiv}'),
        ]),
        sec('Distribuição por status'),
        tabela2(
          [for (final s in StatusDenuncia.values) (s.labelPt, '${d.byStatus[s] ?? 0}')],
          header: true,
        ),
        sec('Distribuição por prioridade'),
        tabela2(
          [for (final p in PrioridadeDenuncia.values) (p.labelPt, '${d.byPri[p] ?? 0}')],
          header: true,
        ),
        sec('Distribuição por categoria'),
        tabela2(
          [for (final c in CategoriaDenuncia.values) (c.labelPt, '${d.byCat[c] ?? 0}')],
          header: true,
        ),
        sec('Distribuição por unidade ou setor'),
        tabela2(
          [for (final e in d.unidadeOrdenadas) (e.key, '${e.value}')],
          header: true,
        ),
        sec('Tempos médios'),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
          columnWidths: {
            0: const pw.FlexColumnWidth(2.4),
            1: const pw.FlexColumnWidth(1.6),
            2: const pw.FlexColumnWidth(0.7),
            3: const pw.FlexColumnWidth(1.3),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey300),
              children: [
                _pdfPad(pw.Text('Indicador', style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold))),
                _pdfPad(pw.Text('Valor', style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold))),
                _pdfPad(
                  pw.Center(
                    child: pw.Text('n', style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                  ),
                ),
                _pdfPad(pw.Text('Obs.', style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold))),
              ],
            ),
            for (final row in <(String, String, int)>[
              (
                'Até 1ª triagem / análise / investigação',
                ComplianceDashboardMetrics.formatDurationPt(
                  d.dur.mediaAtePrimeiraAnalise,
                  sampleSize: d.dur.nPrimeiraAnalise,
                ),
                d.dur.nPrimeiraAnalise,
              ),
              (
                'Até conclusão (concluída ou resolvida)',
                ComplianceDashboardMetrics.formatDurationPt(d.dur.mediaAteConclusao, sampleSize: d.dur.nConclusao),
                d.dur.nConclusao,
              ),
              (
                'Até arquivamento',
                ComplianceDashboardMetrics.formatDurationPt(
                  d.dur.mediaAteArquivamento,
                  sampleSize: d.dur.nArquivamento,
                ),
                d.dur.nArquivamento,
              ),
            ])
              pw.TableRow(
                children: [
                  _pdfPad(pw.Text(row.$1, style: const pw.TextStyle(fontSize: 7.5))),
                  _pdfPad(pw.Text(row.$2, style: const pw.TextStyle(fontSize: 7.5))),
                  _pdfPad(
                    pw.Align(
                      alignment: pw.Alignment.centerRight,
                      child: pw.Text('${row.$3}', style: const pw.TextStyle(fontSize: 7.5)),
                    ),
                  ),
                  _pdfPad(pw.Text(_obsDurTemposMedios(row.$3), style: const pw.TextStyle(fontSize: 7))),
                ],
              ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Metodologia dos tempos: etapasStatusEm quando existir; denúncias sem histórico de etapas não entram nas médias.',
          style: pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
        ),
        if (d.wPrev != null) ...[
          pw.SizedBox(height: 8),
          pw.Text(
            'Nota: janela anterior equivalente — ${d.cohortPrevLength} denúncia(s) na coorte (comparativo; tendência depende da amostra).',
            style: pw.TextStyle(fontSize: 7.5, color: PdfColors.grey800),
          ),
        ],
        if (d.agActive == null) ...[
          pw.SizedBox(height: 8),
          pw.Text(
            'Limitação: métricas derivadas de amostra limitada ($kDashboardDenunciasSampleCap registros), alinhada ao painel P1a.',
            style: pw.TextStyle(fontSize: 7.5, color: PdfColors.grey900),
          ),
        ],
        pw.SizedBox(height: 10),
        pw.Text(
          'Texto integral do critério e metadados: exportação CSV (técnico) ou aba Info do Excel.',
          style: pw.TextStyle(fontSize: 7, color: PdfColors.grey600, fontStyle: pw.FontStyle.italic),
        ),
      ],
    ),
  );

  return await doc.save();
}

pw.Widget _pdfPad(pw.Widget child) =>
    pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3), child: child);

/// Planilha XLSX. Nota: congelar painéis não está exposto pelo pacote `excel` nesta base — evitamos trocar biblioteca só por isso.
Excel _buildWorkbookRelatorioExecutivoConsolidado(_RelatorioExecutivoConsolidadoDados d) {
  final excel = Excel.createExcel();
  excel.rename('Sheet1', 'Resumo');
  excel['Status'];
  excel['Prioridade'];
  excel['Categoria'];
  excel['Unidade'];
  excel['Tempos'];
  excel['Info'];

  final nar = _narrativaRelatorioExecutivo(d);

  _xlsxResumoExecutivo(
    excel['Resumo'],
    d,
    narrativa: nar,
  );
  _xlsxTabelaQuantidade(excel['Status'], 'Status', 'Qtd.', [
    for (final s in StatusDenuncia.values) MapEntry(s.labelPt, d.byStatus[s] ?? 0),
  ]);
  _xlsxTabelaQuantidade(excel['Prioridade'], 'Prioridade', 'Qtd.', [
    for (final p in PrioridadeDenuncia.values) MapEntry(p.labelPt, d.byPri[p] ?? 0),
  ]);
  _xlsxTabelaQuantidade(excel['Categoria'], 'Categoria', 'Qtd.', [
    for (final c in CategoriaDenuncia.values) MapEntry(c.labelPt, d.byCat[c] ?? 0),
  ]);
  _xlsxTabelaQuantidade(excel['Unidade'], 'Unidade / setor', 'Qtd.', d.unidadeOrdenadas);
  _xlsxTemposMedios(excel['Tempos'], d);
  _xlsxMetadados(excel['Info'], d, narrativa: nar);

  return excel;
}

void _xlsxResumoExecutivo(
  Sheet sheet,
  _RelatorioExecutivoConsolidadoDados d, {
  required _NarrativaRelatorioExecutivo narrativa,
}) {
  final titleStyle = CellStyle(bold: true, fontSize: 16);
  final subStyle = CellStyle(bold: true, fontSize: 12);
  final hStyle = CellStyle(bold: true);
  final indicadorValorStyle = CellStyle(
    bold: true,
    horizontalAlign: HorizontalAlign.Right,
    backgroundColorHex: ExcelColor.grey100,
  );
  var r = 0;

  void gap([int linhas = 1]) {
    r += linhas;
  }

  void cell(int col, String text, {CellStyle? style}) {
    sheet.updateCell(
      CellIndex.indexByColumnRow(columnIndex: col, rowIndex: r),
      TextCellValue(text),
      cellStyle: style,
    );
  }

  void rowMeta(String a, String b) {
    cell(0, a);
    sheet.updateCell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r), TextCellValue(b));
    r++;
  }

  void row2(String a, String b, {bool destaqueValor = false}) {
    cell(0, a);
    sheet.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r),
      TextCellValue(b),
      cellStyle: destaqueValor ? indicadorValorStyle : CellStyle(horizontalAlign: HorizontalAlign.Right),
    );
    r++;
  }

  sheet.updateCell(
    CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r),
    TextCellValue('MasterPalm CIPA — Relatório executivo consolidado'),
    cellStyle: titleStyle,
  );
  gap(2);

  if (d.nomeEmpresa != null) rowMeta('Empresa', d.nomeEmpresa!);
  rowMeta('Gerado em', formatDateTimePt(d.geradoEm));
  rowMeta('Período (filtro)', d.periodo.labelPt);
  if (d.w != null) {
    rowMeta(
      'Janela de criação',
      '${formatDateTimePt(d.w!.start)} — ${formatDateTimePt(d.w!.end)}',
    );
  } else {
    rowMeta('Janela de criação', 'Sem recorte (opção “Todas”)');
  }
  gap(2);

  cell(0, 'Contexto', style: subStyle);
  r++;
  cell(0, narrativa.fonte);
  gap(2);

  cell(0, 'Metodologia (resumo)', style: subStyle);
  r++;
  cell(
    0,
    'Coorte por createdAt no período; totais por status/prioridade/categoria refletem o estado atual. '
    'Tempos: etapasStatusEm. Critério e limites completos: aba Info.',
  );
  gap(2);

  cell(0, 'Indicadores principais', style: subStyle);
  r++;
  row2('Total na coorte do período', '${d.coorteN}', destaqueValor: true);
  row2('Abertas (status atual)', '${d.abertas}', destaqueValor: true);
  row2('Concluídas ou resolvidas', '${d.conclRes}', destaqueValor: true);
  row2('Arquivadas', '${d.arquiv}', destaqueValor: true);
  gap(2);

  cell(0, 'Tempos médios (resumo)', style: subStyle);
  r++;
  row2(
    'Até 1ª triagem / análise / investigação',
    ComplianceDashboardMetrics.formatDurationPt(
      d.dur.mediaAtePrimeiraAnalise,
      sampleSize: d.dur.nPrimeiraAnalise,
    ),
  );
  row2(
    'Até conclusão (concluída ou resolvida)',
    ComplianceDashboardMetrics.formatDurationPt(d.dur.mediaAteConclusao, sampleSize: d.dur.nConclusao),
  );
  row2(
    'Até arquivamento',
    ComplianceDashboardMetrics.formatDurationPt(
      d.dur.mediaAteArquivamento,
      sampleSize: d.dur.nArquivamento,
    ),
  );
  gap();
  cell(0, 'Detalhe das bases: aba Tempos.', style: hStyle);
  gap(2);

  if (d.wPrev != null) {
    cell(
      0,
      'Nota — janela anterior: ${d.cohortPrevLength} denúncia(s) na coorte (comparativo; tendência depende da amostra).',
    );
    gap(2);
  }

  if (d.agActive == null) {
    cell(
      0,
      'Limitação: amostra limitada ($kDashboardDenunciasSampleCap registros), alinhada ao painel P1a.',
    );
  }

  sheet.setColumnAutoFit(0);
  sheet.setColumnAutoFit(1);
}

void _xlsxTabelaQuantidade(
  Sheet sheet,
  String colLabel,
  String qLabel,
  List<MapEntry<String, int>> linhas,
) {
  final h = CellStyle(bold: true);
  sheet.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0), TextCellValue(colLabel), cellStyle: h);
  sheet.updateCell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 0), TextCellValue(qLabel), cellStyle: h);
  var i = 1;
  for (final e in linhas) {
    sheet.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: i), TextCellValue(e.key));
    sheet.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: i),
      IntCellValue(e.value),
      cellStyle: CellStyle(horizontalAlign: HorizontalAlign.Right),
    );
    i++;
  }
  sheet.setColumnAutoFit(0);
  sheet.setColumnAutoFit(1);
}

void _xlsxTemposMedios(Sheet sheet, _RelatorioExecutivoConsolidadoDados d) {
  final h = CellStyle(bold: true);
  final heads = ['Indicador', 'Valor', 'Casos válidos', 'Observação'];
  for (var c = 0; c < heads.length; c++) {
    sheet.updateCell(
      CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0),
      TextCellValue(heads[c]),
      cellStyle: h,
    );
  }

  final linhas = <(String label, Duration? med, int n)>[
    ('Até 1ª triagem / análise / investigação', d.dur.mediaAtePrimeiraAnalise, d.dur.nPrimeiraAnalise),
    ('Até conclusão (concluída ou resolvida)', d.dur.mediaAteConclusao, d.dur.nConclusao),
    ('Até arquivamento', d.dur.mediaAteArquivamento, d.dur.nArquivamento),
  ];

  var r = 1;
  for (final L in linhas) {
    sheet.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r), TextCellValue(L.$1));
    sheet.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r),
      TextCellValue(ComplianceDashboardMetrics.formatDurationPt(L.$2, sampleSize: L.$3)),
    );
    sheet.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: r),
      IntCellValue(L.$3),
      cellStyle: CellStyle(horizontalAlign: HorizontalAlign.Right),
    );
    sheet.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: r),
      TextCellValue(_obsDurTemposMedios(L.$3)),
    );
    r++;
  }
  r++;
  sheet.updateCell(
    CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r),
    TextCellValue(
      'Metodologia: usa etapasStatusEm quando existir. Denúncias sem histórico de etapas não entram nas médias.',
    ),
  );

  for (var c = 0; c < 4; c++) {
    sheet.setColumnAutoFit(c);
  }
}

void _xlsxMetadados(
  Sheet sheet,
  _RelatorioExecutivoConsolidadoDados d, {
  required _NarrativaRelatorioExecutivo narrativa,
}) {
  final h = CellStyle(bold: true);
  var r = 0;
  void pair(String k, String v) {
    sheet.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r), TextCellValue(k), cellStyle: h);
    sheet.updateCell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r), TextCellValue(v));
    r++;
  }

  pair('Critério do relatório', narrativa.criterioCompleto);
  if (d.w != null) {
    pair('Janela de datas (criação)', '${formatDateTimePt(d.w!.start)} — ${formatDateTimePt(d.w!.end)}');
  } else {
    pair('Janela de datas (criação)', 'Sem recorte (opção “Todas”)');
  }
  if (d.nomeEmpresa != null) pair('Empresa', d.nomeEmpresa!);
  if (d.empresaId != null) pair('Tenant / empresa (id)', d.empresaId!);
  pair('Versão do relatório', '1');
  r++;
  sheet.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r), TextCellValue('Fonte das métricas'), cellStyle: h);
  r++;
  sheet.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r), TextCellValue(narrativa.fonte));
  r++;
  sheet.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r), TextCellValue(narrativa.limiteAmostra));
  r += 2;
  sheet.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r), TextCellValue('Observações técnicas'), cellStyle: h);
  r++;
  sheet.updateCell(
    CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r),
    TextCellValue(
      'Registros na amostra carregada: ${d.listSampleCount}. '
      'Denúncias na coorte do período: ${d.coorteN}. '
      'UTF-8. CSV = export técnico; PDF/XLSX = leitura executiva.',
    ),
  );

  sheet.setColumnAutoFit(0);
  sheet.setColumnAutoFit(1);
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

import '../../models/compliance_metricas_diaria.dart';
import '../../models/denuncia.dart';
import '../../models/enums.dart';
import 'compliance_dashboard_metrics.dart';

/// Janelas atual + anterior (agregação diária), para painel e tendência.
class ComplianceAggregatedWindows {
  const ComplianceAggregatedWindows({this.current, this.previous});

  final ComplianceAggregatedPeriod? current;
  final ComplianceAggregatedPeriod? previous;
}

/// Fonte usada nos cartões do painel / relatório.
enum ComplianceMetricsDataSource {
  /// Amostra limitada (até [kDashboardDenunciasSampleCap]).
  sample,

  /// Soma dos documentos diários materializados (America/Sao Paulo).
  aggregated,
}

/// Soma de documentos `compliance_metricas_diarias` em um conjunto de dias civis.
class ComplianceAggregatedPeriod {
  ComplianceAggregatedPeriod({
    required this.dayKeysQueried,
    required this.docsRead,
    required this.cohortTotalCriadas,
    required this.byStatus,
    required this.byPrioridade,
    required this.byCategoria,
    required this.byUnidade,
    required this.sumMicrosPrimeiraAnalise,
    required this.nPrimeiraAnalise,
    required this.sumMicrosConclusao,
    required this.nConclusao,
    required this.sumMicrosArquivamento,
    required this.nArquivamento,
  });

  final List<String> dayKeysQueried;
  final int docsRead;
  final int cohortTotalCriadas;
  final Map<String, int> byStatus;
  final Map<String, int> byPrioridade;
  final Map<String, int> byCategoria;
  final Map<String, int> byUnidade;
  final int sumMicrosPrimeiraAnalise;
  final int nPrimeiraAnalise;
  final int sumMicrosConclusao;
  final int nConclusao;
  final int sumMicrosArquivamento;
  final int nArquivamento;

  static Map<String, int> _mergeMaps(Iterable<Map<String, int>> maps) {
    final o = <String, int>{};
    for (final m in maps) {
      for (final e in m.entries) {
        o[e.key] = (o[e.key] ?? 0) + e.value;
      }
    }
    return o;
  }

  static ComplianceAggregatedPeriod? merge(
    List<ComplianceMetricasDiaria?> docs,
    List<String> dayKeysQueried,
  ) {
    final valid = docs.whereType<ComplianceMetricasDiaria>().toList();
    if (valid.isEmpty) return null;

    var cohort = 0;
    for (final d in valid) {
      cohort += d.criadas;
    }

    return ComplianceAggregatedPeriod(
      dayKeysQueried: dayKeysQueried,
      docsRead: valid.length,
      cohortTotalCriadas: cohort,
      byStatus: _mergeMaps(valid.map((d) => d.porStatusAtual)),
      byPrioridade: _mergeMaps(valid.map((d) => d.porPrioridadeAtual)),
      byCategoria: _mergeMaps(valid.map((d) => d.porCategoriaAtual)),
      byUnidade: _mergeMaps(valid.map((d) => d.porUnidadeAtual)),
      sumMicrosPrimeiraAnalise: valid.fold(0, (a, d) => a + d.sumMicrosPrimeiraAnalise),
      nPrimeiraAnalise: valid.fold(0, (a, d) => a + d.nPrimeiraAnalise),
      sumMicrosConclusao: valid.fold(0, (a, d) => a + d.sumMicrosConclusao),
      nConclusao: valid.fold(0, (a, d) => a + d.nConclusao),
      sumMicrosArquivamento: valid.fold(0, (a, d) => a + d.sumMicrosArquivamento),
      nArquivamento: valid.fold(0, (a, d) => a + d.nArquivamento),
    );
  }

  int countAbertas() {
    var n = 0;
    for (final e in byStatus.entries) {
      final s = StatusDenuncia.fromString(e.key);
      if (s != null && s.isAbertaCompliance) n += e.value;
    }
    return n;
  }

  int countConclRes() {
    var n = 0;
    for (final e in byStatus.entries) {
      final s = StatusDenuncia.fromString(e.key);
      if (s == StatusDenuncia.concluida || s == StatusDenuncia.resolvida) n += e.value;
    }
    return n;
  }

  int countArquivadas() => byStatus[StatusDenuncia.arquivada.firestoreValue] ?? 0;

  Map<StatusDenuncia, int> mapStatusEnums() {
    final m = <StatusDenuncia, int>{for (final s in StatusDenuncia.values) s: 0};
    for (final e in byStatus.entries) {
      final s = StatusDenuncia.fromString(e.key);
      if (s != null) m[s] = (m[s] ?? 0) + e.value;
    }
    return m;
  }

  Map<PrioridadeDenuncia, int> mapPrioridadeEnums() {
    final m = <PrioridadeDenuncia, int>{for (final p in PrioridadeDenuncia.values) p: 0};
    for (final e in byPrioridade.entries) {
      final p = PrioridadeDenuncia.fromString(e.key);
      if (p != null) m[p] = (m[p] ?? 0) + e.value;
    }
    return m;
  }

  Map<CategoriaDenuncia, int> mapCategoriaEnums() {
    final m = <CategoriaDenuncia, int>{for (final c in CategoriaDenuncia.values) c: 0};
    for (final e in byCategoria.entries) {
      final c = CategoriaDenuncia.fromString(e.key);
      if (c != null) m[c] = (m[c] ?? 0) + e.value;
    }
    return m;
  }

  Duration? meanPrimeiraAnalise() {
    if (nPrimeiraAnalise <= 0) return null;
    return Duration(microseconds: sumMicrosPrimeiraAnalise ~/ nPrimeiraAnalise);
  }

  Duration? meanConclusao() {
    if (nConclusao <= 0) return null;
    return Duration(microseconds: sumMicrosConclusao ~/ nConclusao);
  }

  Duration? meanArquivamento() {
    if (nArquivamento <= 0) return null;
    return Duration(microseconds: sumMicrosArquivamento ~/ nArquivamento);
  }

  /// Heurística conservadora: usar agregado se cobrir a maior parte da amostra.
  ///
  /// - Coortes pequenas na amostra (≤30): exige cobrir **toda** a amostra no recorte (`agg >= nS`) para
  ///   evitar falso positivo com agregado parcialmente preenchido.
  /// - Coortes maiores: ≥85% da amostra.
  /// - `agg >= nS` cobre também o caso amostra no teto de 500 e universo maior (agg > nS).
  static bool shouldPreferAggregated({
    required ComplianceAggregatedPeriod agg,
    required List<Denuncia> sample,
    required ({DateTime start, DateTime end})? window,
  }) {
    if (agg.cohortTotalCriadas <= 0) return false;
    if (window == null) return false;
    final cohortSample = ComplianceDashboardMetrics.cohortCreatedInWindow(sample, window);
    final nS = cohortSample.length;
    if (nS == 0) return true;
    if (agg.cohortTotalCriadas >= nS) return true;
    if (nS <= 30) return false;
    return agg.cohortTotalCriadas >= (nS * 0.85).floor();
  }

  /// Diagnóstico legível (log, suporte, debug) — não altera regra de negócio.
  static String describePreferAggregatedDecision({
    required ComplianceAggregatedPeriod? agg,
    required List<Denuncia> sample,
    required ({DateTime start, DateTime end})? window,
  }) {
    if (agg == null) return 'agregado: null (sem docs ou merge vazio)';
    if (agg.cohortTotalCriadas <= 0) return 'agregado: cohortTotalCriadas=0 → não usar';
    if (window == null) return 'janela: null (ex.: período “Todas”) → não usar agregado';
    final nS = ComplianceDashboardMetrics.cohortCreatedInWindow(sample, window).length;
    final use = shouldPreferAggregated(agg: agg, sample: sample, window: window);
    final ratio = nS == 0 ? 'n/a' : (agg.cohortTotalCriadas / nS).toStringAsFixed(2);
    return 'useAggregated=$use; agg.cohortTotalCriadas=${agg.cohortTotalCriadas}; amostraNaJanela=$nS; '
        'ratio=$ratio; docsLidos=${agg.docsRead}; diasConsultados=${agg.dayKeysQueried.length}';
  }
}

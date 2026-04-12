import '../../models/denuncia.dart';
import '../../models/enums.dart';

/// Limite atual do repositório [DenunciaRepository.fetchForDashboard] — documentado na UI.
const int kDashboardDenunciasSampleCap = 500;

/// Filtro de janela para métricas (aplicado sobre `createdAt`).
enum DashboardPeriodFilter {
  dias7,
  dias30,
  dias60,
  dias90,
  todos,
}

extension DashboardPeriodFilterX on DashboardPeriodFilter {
  String get labelPt {
    switch (this) {
      case DashboardPeriodFilter.dias7:
        return '7 dias';
      case DashboardPeriodFilter.dias30:
        return '30 dias';
      case DashboardPeriodFilter.dias60:
        return '60 dias';
      case DashboardPeriodFilter.dias90:
        return '90 dias';
      case DashboardPeriodFilter.todos:
        return 'Todas (amostra)';
    }
  }

  /// `null` = sem recorte por data (usa toda a lista carregada).
  Duration? get duration {
    switch (this) {
      case DashboardPeriodFilter.dias7:
        return const Duration(days: 7);
      case DashboardPeriodFilter.dias30:
        return const Duration(days: 30);
      case DashboardPeriodFilter.dias60:
        return const Duration(days: 60);
      case DashboardPeriodFilter.dias90:
        return const Duration(days: 90);
      case DashboardPeriodFilter.todos:
        return null;
    }
  }
}

/// Variação simples entre dois inteiros (ex.: período atual vs anterior).
class IntTrend {
  const IntTrend({required this.current, required this.previous});

  final int current;
  final int previous;

  int get delta => current - previous;

  /// Percentual do anterior para o atual; `null` se não aplicável.
  double? get percentChange {
    if (previous == 0) return current == 0 ? 0.0 : null;
    return ((current - previous) / previous) * 100.0;
  }

  String get arrow {
    if (delta > 0) return '↑';
    if (delta < 0) return '↓';
    return '→';
  }
}

class ComplianceDashboardMetrics {
  ComplianceDashboardMetrics._();

  static DateTime _nowTruncated(DateTime now) => now;

  /// [inclusiveEnd] — típico `DateTime.now()`.
  static ({DateTime start, DateTime end})? windowForFilter(
    DashboardPeriodFilter filter,
    DateTime inclusiveEnd,
  ) {
    final d = filter.duration;
    if (d == null) return null;
    final end = _nowTruncated(inclusiveEnd);
    final start = end.subtract(d);
    return (start: start, end: end);
  }

  /// Janela imediatamente anterior, mesma duração (para tendência).
  static ({DateTime start, DateTime end})? previousWindow(
    DashboardPeriodFilter filter,
    DateTime inclusiveEnd,
  ) {
    final w = windowForFilter(filter, inclusiveEnd);
    if (w == null) return null;
    final len = w.end.difference(w.start);
    final end = w.start;
    final start = end.subtract(len);
    return (start: start, end: end);
  }

  static bool _createdInRange(Denuncia d, DateTime start, DateTime end) {
    final c = d.createdAt;
    if (c == null) return false;
    return !c.isBefore(start) && !c.isAfter(end);
  }

  /// Denúncias com `createdAt` na janela `[start, end]`. Se [window] for null, retorna [all] com `createdAt != null`.
  static List<Denuncia> cohortCreatedInWindow(
    List<Denuncia> all,
    ({DateTime start, DateTime end})? window,
  ) {
    if (window == null) {
      return all.where((d) => d.createdAt != null).toList();
    }
    return all.where((d) => _createdInRange(d, window.start, window.end)).toList();
  }

  static Map<StatusDenuncia, int> countByStatus(Iterable<Denuncia> cohort) {
    final m = <StatusDenuncia, int>{for (final s in StatusDenuncia.values) s: 0};
    for (final d in cohort) {
      m[d.status] = (m[d.status] ?? 0) + 1;
    }
    return m;
  }

  static Map<PrioridadeDenuncia, int> countByPrioridade(Iterable<Denuncia> cohort) {
    final m = <PrioridadeDenuncia, int>{for (final p in PrioridadeDenuncia.values) p: 0};
    for (final d in cohort) {
      m[d.prioridade] = (m[d.prioridade] ?? 0) + 1;
    }
    return m;
  }

  static Map<CategoriaDenuncia, int> countByCategoria(Iterable<Denuncia> cohort) {
    final m = <CategoriaDenuncia, int>{for (final c in CategoriaDenuncia.values) c: 0};
    for (final d in cohort) {
      m[d.categoria] = (m[d.categoria] ?? 0) + 1;
    }
    return m;
  }

  /// Chave = nome da unidade ou "Sem filial / unidade".
  static Map<String, int> countByUnidade(Iterable<Denuncia> cohort) {
    final m = <String, int>{};
    for (final d in cohort) {
      final k = (d.unidadeNome != null && d.unidadeNome!.trim().isNotEmpty)
          ? d.unidadeNome!.trim()
          : 'Sem filial / unidade';
      m[k] = (m[k] ?? 0) + 1;
    }
    return m;
  }

  /// Primeiro contato operacional: `em_analise`, senão `triagem`, senão `em_investigacao`.
  static DateTime? _primeiraAnaliseOuTriagem(Map<String, DateTime>? m) {
    if (m == null) return null;
    final a = m[StatusDenuncia.emAnalise.firestoreValue];
    final t = m[StatusDenuncia.triagem.firestoreValue];
    final i = m[StatusDenuncia.emInvestigacao.firestoreValue];
    final candidates = [a, t, i].whereType<DateTime>().toList();
    if (candidates.isEmpty) return null;
    candidates.sort();
    return candidates.first;
  }

  static DateTime? _primeiraConclusao(Map<String, DateTime>? m) {
    if (m == null) return null;
    final c = m[StatusDenuncia.concluida.firestoreValue];
    final r = m[StatusDenuncia.resolvida.firestoreValue];
    final candidates = [c, r].whereType<DateTime>().toList();
    if (candidates.isEmpty) return null;
    candidates.sort();
    return candidates.first;
  }

  static DateTime? _arquivadaEm(Map<String, DateTime>? m) =>
      m?[StatusDenuncia.arquivada.firestoreValue];

  static Duration? _diff(DateTime? start, DateTime? end) {
    if (start == null || end == null) return null;
    final d = end.difference(start);
    return d.isNegative ? null : d;
  }

  /// Média apenas com casos que têm duração válida; lista vazia => insuficiente.
  static Duration? meanDuration(List<Duration> ds) {
    if (ds.isEmpty) return null;
    final sum = ds.fold<int>(0, (a, b) => a + b.inMicroseconds);
    return Duration(microseconds: sum ~/ ds.length);
  }

  static String formatDurationPt(Duration? d, {required int sampleSize}) {
    if (d == null) {
      return sampleSize == 0 ? 'Dados insuficientes' : '—';
    }
    if (sampleSize < 2) {
      return '${_fmtDur(d)} (1 caso; indicativo)';
    }
    return _fmtDur(d);
  }

  static String _fmtDur(Duration d) {
    if (d.inDays >= 1) {
      final days = d.inHours / 24.0;
      return '${days.toStringAsFixed(1)} dia(s)';
    }
    if (d.inHours >= 1) {
      return '${d.inHours} h';
    }
    return '${d.inMinutes} min';
  }

  /// Tempos médios no [cohort] (já filtrado por período de criação).
  static ({
    Duration? mediaAtePrimeiraAnalise,
    int nPrimeiraAnalise,
    Duration? mediaAteConclusao,
    int nConclusao,
    Duration? mediaAteArquivamento,
    int nArquivamento,
  }) computeMeanDurations(List<Denuncia> cohort) {
    final da = <Duration>[];
    final dc = <Duration>[];
    final darq = <Duration>[];

    for (final d in cohort) {
      final created = d.createdAt;
      if (created == null) continue;
      final m = d.etapasStatusEm;

      final pa = _primeiraAnaliseOuTriagem(m);
      final diffA = _diff(created, pa);
      if (diffA != null) da.add(diffA);

      final pc = _primeiraConclusao(m);
      final diffC = _diff(created, pc);
      if (diffC != null) dc.add(diffC);

      final parq = _arquivadaEm(m);
      final diffArq = _diff(created, parq);
      if (diffArq != null) darq.add(diffArq);
    }

    return (
      mediaAtePrimeiraAnalise: meanDuration(da),
      nPrimeiraAnalise: da.length,
      mediaAteConclusao: meanDuration(dc),
      nConclusao: dc.length,
      mediaAteArquivamento: meanDuration(darq),
      nArquivamento: darq.length,
    );
  }
}

import '../../models/denuncia.dart';
import 'compliance_aggregated_period.dart';
import 'compliance_dashboard_metrics.dart';

/// Utilitários operacionais para inspecionar a escolha agregado vs amostra (sem UI nova).
///
/// Uso típico: log temporário, `debugPrint` em desenvolvimento, ou copiar texto para suporte.
class ComplianceAggregatedDiagnostics {
  ComplianceAggregatedDiagnostics._();

  /// Mesma decisão do painel/relatório, com texto explicativo para auditoria.
  static String explainSource({
    required ComplianceAggregatedPeriod? agg,
    required List<Denuncia> sample,
    required DashboardPeriodFilter period,
    DateTime? now,
  }) {
    final end = now ?? DateTime.now();
    final w = ComplianceDashboardMetrics.windowForFilter(period, end);
    return ComplianceAggregatedPeriod.describePreferAggregatedDecision(
      agg: agg,
      sample: sample,
      window: w,
    );
  }
}

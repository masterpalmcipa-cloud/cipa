import 'package:flutter/foundation.dart' show kDebugMode, kProfileMode;

/// Nível local de risco (heurísticas leves). Decisões críticas ficam no backend.
enum AppSecurityRiskLevel {
  normal,
  atencao,
  altoRisco,
  bloqueado,
}

/// Política por camadas: o app não bloqueia fluxo só com sinal local fraco.
class AppSecurityRiskPolicy {
  /// Snapshot rápido para telemetria/UX futura — não usar como única barreira.
  static AppSecurityRiskLevel localExecutionSnapshot() {
    if (kDebugMode || kProfileMode) return AppSecurityRiskLevel.atencao;
    return AppSecurityRiskLevel.normal;
  }
}

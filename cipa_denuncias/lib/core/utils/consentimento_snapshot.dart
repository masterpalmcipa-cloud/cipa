import '../../models/empresa.dart';

/// Snapshot mínimo persistido na denúncia (evita duplicar texto longo no Firestore).
String buildConsentimentoResumo(Empresa empresa) {
  final t = empresa.consentimentoTexto?.trim();
  if (t == null || t.isEmpty) {
    return 'ciencia_padrao_v1';
  }
  if (t.length > 480) {
    return '${t.substring(0, 477)}...';
  }
  return t;
}

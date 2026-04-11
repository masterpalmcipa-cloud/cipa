/// Tópico FCM por tenant — deve ser idêntico ao usado nas Cloud Functions (`fcm_tenant_notify.ts`).
String fcmTenantTopicForEmpresa(String empresaId) {
  final raw = empresaId.trim();
  if (raw.isEmpty) return '';
  final safe = raw.replaceAll(RegExp(r'[^a-zA-Z0-9\-_.~%]'), '_');
  return 'cipa_e_$safe';
}

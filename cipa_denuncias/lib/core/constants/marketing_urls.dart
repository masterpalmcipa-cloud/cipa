/// URLs da landing pública — ajuste antes do deploy em produção.
///
/// Domínio previsto: `https://cipa.masterpalm.com.br`
abstract final class MarketingUrls {
  /// E-mail comercial / contato (padrão da landing e mailto).
  static const String emailContatoPadrao = 'masterpalm26@gmail.com';

  /// APK Android servido pelo mesmo hosting da landing (`web/downloads/` → `firebase deploy`).
  /// URL fixa: cada `release_android_web` substitui o ficheiro; não é preciso alterar o Firestore.
  static const String downloadAppAndroidPadrao =
      'https://cipa.masterpalm.com.br/downloads/MasterPalmCipa.apk';

  /// WhatsApp MasterPalm — link oficial (QR / conversa).
  static const String solicitarDemonstracao = 'https://wa.me/qr/QYBXY5POLESGH1';

  /// Site institucional MasterPalm (referência visual / marca).
  static const String siteMasterpalm = 'https://www.masterpalm.com.br';

  /// Canonical da landing CIPA (SEO / compartilhamento).
  static const String canonicalLanding = 'https://cipa.masterpalm.com.br/';

  /// Termos de uso — substituir pela URL definitiva quando existir página pública.
  static const String termosDeUso = 'https://cipa.masterpalm.com.br/termos';

  /// E-mail de contato comercial (mailto).
  static const String mailtoContato =
      'mailto:masterpalm26@gmail.com?subject=MasterPalm%20CIPA';
}

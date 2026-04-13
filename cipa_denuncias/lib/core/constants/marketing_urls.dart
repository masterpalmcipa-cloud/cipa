/// URLs da landing pública — ajuste antes do deploy em produção.
///
/// **Domínio de produção:** `https://cipa.mastepalm.com.br` (domínio `mastepalm.com.br`,
/// subdomínio `cipa`). Exige registro DNS (CNAME/A) + domínio personalizado no Firebase Hosting.
/// Se ainda aparecer `DNS_PROBE_FINISHED_NXDOMAIN`, a DNS ainda não aponta para o Hosting;
/// para testes use `https://masterpalm-cipa.web.app` trocando só [hostingPublicOrigin].
abstract final class MarketingUrls {
  /// Origem HTTPS do site (mesmo projeto que `firebase deploy` do Hosting).
  static const String hostingPublicOrigin = 'https://cipa.mastepalm.com.br';

  /// E-mail comercial / contato (padrão da landing e mailto).
  static const String emailContatoPadrao = 'masterpalm26@gmail.com';

  /// APK Android servido pelo mesmo hosting da landing (`web/downloads/` → `firebase deploy`).
  /// URL fixa: cada `release_android_web` substitui o ficheiro; não é preciso alterar o Firestore.
  static const String downloadAppAndroidPadrao =
      '$hostingPublicOrigin/downloads/MasterPalmCipa.apk';

  /// WhatsApp MasterPalm — link oficial (QR / conversa).
  static const String solicitarDemonstracao = 'https://wa.me/qr/QYBXY5POLESGH1';

  /// Site institucional MasterPalm (referência visual / marca).
  static const String siteMasterpalm = 'https://www.masterpalm.com.br';

  /// Canonical da landing CIPA (SEO / compartilhamento).
  static const String canonicalLanding = '$hostingPublicOrigin/';

  /// Termos de uso — rota pública `/termos` na mesma origem (canonical HTTPS).
  static const String termosDeUso = '$hostingPublicOrigin/termos';

  /// E-mail de contato comercial (mailto).
  static const String mailtoContato =
      'mailto:masterpalm26@gmail.com?subject=MasterPalm%20CIPA';
}

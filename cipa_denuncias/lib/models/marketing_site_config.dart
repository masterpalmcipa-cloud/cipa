import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants/marketing_urls.dart';
import '../core/utils/date_utils.dart';

/// Monta a URL aberta pelos botões de demonstração / WhatsApp na landing.
/// Prioridade: [numero] (somente dígitos → `wa.me`) → [legacyUrl] (link antigo no Firestore) → padrão do app.
String marketingResolveWhatsappLaunchUrl({
  required String numero,
  required String legacyUrl,
}) {
  final n = numero.trim();
  if (n.isNotEmpty) {
    final digits = n.replaceAll(RegExp(r'\D'), '');
    if (digits.isNotEmpty) {
      return 'https://wa.me/$digits';
    }
  }
  final u = legacyUrl.trim();
  if (u.isNotEmpty) return u;
  return MarketingUrls.solicitarDemonstracao;
}

/// Conteúdo público da landing (`config/marketing_site`) — editável só pelo dono.
class MarketingSiteConfig {
  const MarketingSiteConfig({
    this.heroBadgeText = '',
    this.heroTitle = '',
    this.heroSubtitle = '',
    this.heroTagline = '',
    this.heroImageUrl = '',
    this.whatsappDemonstracaoNumero = '',
    this.whatsappDemonstracaoUrl = '',
    this.emailContato = '',
    this.emailAssunto = '',
    this.urlTermosUso = '',
    this.urlSiteMasterpalm = '',
    this.urlDownloadAppAndroid = '',
    this.updatedAt,
  });

  final String heroBadgeText;
  final String heroTitle;
  final String heroSubtitle;
  final String heroTagline;
  /// URL HTTPS da imagem de capa do hero (opcional).
  final String heroImageUrl;
  /// Número do WhatsApp para demonstração (E.164 ou com máscara); dígitos viram `https://wa.me/...`.
  final String whatsappDemonstracaoNumero;
  /// Legado: URL completa salva antes do campo por número. Leitura só se [whatsappDemonstracaoNumero] vazio.
  final String whatsappDemonstracaoUrl;
  final String emailContato;
  final String emailAssunto;
  final String urlTermosUso;
  final String urlSiteMasterpalm;
  /// Play Store ou APK (HTTPS). Vazio = não exibir botão de download na landing.
  final String urlDownloadAppAndroid;
  final DateTime? updatedAt;

  bool get temDownloadAppAndroid => urlDownloadAppAndroid.trim().isNotEmpty;

  /// Mescla Firestore com valores padrão do app (quando campo vazio).
  MarketingSiteConfig get effective {
    String orDef(String v, String d) => v.trim().isEmpty ? d : v.trim();

    final waLaunch = marketingResolveWhatsappLaunchUrl(
      numero: whatsappDemonstracaoNumero,
      legacyUrl: whatsappDemonstracaoUrl,
    );

    return MarketingSiteConfig(
      heroBadgeText: orDef(
        heroBadgeText,
        'Canal corporativo · denúncias internas · CIPA & compliance',
      ),
      heroTitle: orDef(
        heroTitle,
        'Canal de denúncias e gestão CIPA com mais segurança, organização e rastreabilidade.',
      ),
      heroSubtitle: orDef(
        heroSubtitle,
        'O MasterPalm CIPA ajuda empresas a registrar, acompanhar e organizar denúncias internas com protocolo, '
        'sigilo e controle completo das tratativas.',
      ),
      heroTagline: orDef(
        heroTagline,
        'Ideal para empresas que precisam de um processo mais seguro, moderno e profissional.',
      ),
      heroImageUrl: heroImageUrl.trim(),
      whatsappDemonstracaoNumero: whatsappDemonstracaoNumero.trim(),
      whatsappDemonstracaoUrl: waLaunch,
      emailContato: orDef(emailContato, MarketingUrls.emailContatoPadrao),
      emailAssunto: orDef(emailAssunto, 'MasterPalm CIPA'),
      urlTermosUso: orDef(urlTermosUso, MarketingUrls.termosDeUso),
      urlSiteMasterpalm: orDef(urlSiteMasterpalm, MarketingUrls.siteMasterpalm),
      urlDownloadAppAndroid: orDef(urlDownloadAppAndroid, MarketingUrls.downloadAppAndroidPadrao),
      updatedAt: updatedAt,
    );
  }

  /// `mailto:` para CTAs e rodapé (usa [emailContato] e [emailAssunto] já preenchidos ou padrão).
  String get mailtoContatoUri {
    final e = emailContato.trim().isEmpty ? MarketingUrls.emailContatoPadrao : emailContato.trim();
    final s = emailAssunto.trim().isEmpty ? 'MasterPalm CIPA' : emailAssunto.trim();
    return 'mailto:$e?subject=${Uri.encodeComponent(s)}';
  }

  factory MarketingSiteConfig.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return MarketingSiteConfig(
      heroBadgeText: d['heroBadgeText'] as String? ?? '',
      heroTitle: d['heroTitle'] as String? ?? '',
      heroSubtitle: d['heroSubtitle'] as String? ?? '',
      heroTagline: d['heroTagline'] as String? ?? '',
      heroImageUrl: d['heroImageUrl'] as String? ?? '',
      whatsappDemonstracaoNumero: d['whatsappDemonstracaoNumero'] as String? ?? '',
      whatsappDemonstracaoUrl: d['whatsappDemonstracaoUrl'] as String? ?? '',
      emailContato: d['emailContato'] as String? ?? '',
      emailAssunto: d['emailAssunto'] as String? ?? '',
      urlTermosUso: d['urlTermosUso'] as String? ?? '',
      urlSiteMasterpalm: d['urlSiteMasterpalm'] as String? ?? '',
      urlDownloadAppAndroid: d['urlDownloadAppAndroid'] as String? ?? '',
      updatedAt: timestampToDateTime(d['updatedAt']),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'heroBadgeText': heroBadgeText,
      'heroTitle': heroTitle,
      'heroSubtitle': heroSubtitle,
      'heroTagline': heroTagline,
      'heroImageUrl': heroImageUrl,
      'whatsappDemonstracaoNumero': whatsappDemonstracaoNumero,
      'whatsappDemonstracaoUrl': whatsappDemonstracaoUrl,
      'emailContato': emailContato,
      'emailAssunto': emailAssunto,
      'urlTermosUso': urlTermosUso,
      'urlSiteMasterpalm': urlSiteMasterpalm,
      'urlDownloadAppAndroid': urlDownloadAppAndroid,
    };
  }
}

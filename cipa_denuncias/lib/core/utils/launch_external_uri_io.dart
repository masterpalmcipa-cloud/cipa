import 'package:url_launcher/url_launcher.dart';

/// Abre URI em apps mobile/desktop (fora do navegador).
Future<bool> launchExternalUriImpl(Uri uri) async {
  if (await canLaunchUrl(uri)) {
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
  return false;
}

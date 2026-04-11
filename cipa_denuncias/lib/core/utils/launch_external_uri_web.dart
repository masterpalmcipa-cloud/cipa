import 'package:web/web.dart';

/// Abre URI no navegador — não depende do registrador do plugin `url_launcher`.
Future<bool> launchExternalUriImpl(Uri uri) async {
  window.open(uri.toString(), '_blank', 'noopener,noreferrer');
  return true;
}

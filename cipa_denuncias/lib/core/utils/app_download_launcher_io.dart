import 'launch_external_uri.dart';

/// Mobile/desktop: abre o URL do APK no gestor de downloads / navegador.
Future<void> launchAppDownloadImpl(Uri? uri) async {
  if (uri == null) return;
  await launchExternalUri(uri);
}

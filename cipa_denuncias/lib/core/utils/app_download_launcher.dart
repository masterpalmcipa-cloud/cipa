import 'app_download_launcher_io.dart' if (dart.library.html) 'app_download_launcher_web.dart' as impl;

/// Abre ou descarrega o ficheiro do app (APK na web com atributo `download`).
Future<void> launchAppDownload(Uri? uri) => impl.launchAppDownloadImpl(uri);

import 'dart:typed_data';

import 'browser_file_download_stub.dart'
    if (dart.library.html) 'browser_file_download_web.dart' as impl;

/// Dispara o download de um arquivo no browser (Web). Em outras plataformas, não faz nada.
Future<void> triggerBrowserDownload(Uint8List bytes, String filename) async {
  await impl.triggerBrowserDownload(bytes, filename);
}

bool get browserDownloadSupported => impl.browserDownloadSupported;

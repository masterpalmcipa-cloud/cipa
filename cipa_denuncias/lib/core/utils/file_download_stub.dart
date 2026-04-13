import 'package:flutter/services.dart';

Future<void> downloadTextFile(String filename, String content) async {
  await Clipboard.setData(ClipboardData(text: content));
}

Future<void> downloadBinaryFile(
  String filename,
  Uint8List bytes, {
  String mimeType = 'application/octet-stream',
}) async {
  // Ambiente sem web/io (testes): sem sistema de ficheiros partilhável.
}

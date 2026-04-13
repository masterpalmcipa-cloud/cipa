import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

Future<void> downloadTextFile(String filename, String content) async {
  await Share.share(content, subject: filename);
}

Future<void> downloadBinaryFile(
  String filename,
  Uint8List bytes, {
  String mimeType = 'application/octet-stream',
}) async {
  await Share.shareXFiles(
    [
      XFile.fromData(
        bytes,
        name: filename,
        mimeType: mimeType,
      ),
    ],
    subject: filename,
  );
}

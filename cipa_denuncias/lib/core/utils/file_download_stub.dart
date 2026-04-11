import 'package:flutter/services.dart';

Future<void> downloadTextFile(String filename, String content) async {
  await Clipboard.setData(ClipboardData(text: content));
}

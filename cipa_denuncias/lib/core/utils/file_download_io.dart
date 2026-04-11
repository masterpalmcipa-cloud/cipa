import 'package:share_plus/share_plus.dart';

Future<void> downloadTextFile(String filename, String content) async {
  await Share.share(content, subject: filename);
}

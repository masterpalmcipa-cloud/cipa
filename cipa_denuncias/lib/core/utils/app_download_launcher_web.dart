// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:html' as html;

/// Web: força download do `.apk` com `<a download>` (evita `window.open` só mostrar em branco).
Future<void> launchAppDownloadImpl(Uri? uri) async {
  if (uri == null) return;
  var href = uri.toString();
  if (uri.host.isEmpty) {
    final path = uri.path.isEmpty ? '/' : (uri.path.startsWith('/') ? uri.path : '/${uri.path}');
    final q = uri.hasQuery ? '?${uri.query}' : '';
    final f = uri.hasFragment ? '#${uri.fragment}' : '';
    href = '${html.window.location.origin}$path$q$f';
  }
  final name = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : 'MasterPalmCipa.apk';
  final a = html.AnchorElement(href: href)
    ..setAttribute('download', name.endsWith('.apk') ? name : 'MasterPalmCipa.apk')
    ..style.display = 'none';
  html.document.body?.append(a);
  a.click();
  a.remove();
}

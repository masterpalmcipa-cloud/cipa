import 'launch_external_uri_io.dart' if (dart.library.html) 'launch_external_uri_web.dart' as impl;

/// Abre [uri] no navegador ou app externo.
///
/// Na **web** usa `window.open` (evita `MissingPluginException` quando o
/// `url_launcher` não está registrado no build/hosting).
Future<bool> launchExternalUri(Uri uri) => impl.launchExternalUriImpl(uri);

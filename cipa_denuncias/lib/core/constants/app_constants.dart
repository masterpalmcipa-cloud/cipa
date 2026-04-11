/// Limites e constantes globais (upload, validação).
abstract final class AppConstants {
  static const int maxImageBytes = 5 * 1024 * 1024;
  static const List<String> allowedImageMime = [
    'image/jpeg',
    'image/png',
    'image/webp',
  ];
  static const String storageDenunciasPath = 'denuncias';
  static const String origemQr = 'qr';
}

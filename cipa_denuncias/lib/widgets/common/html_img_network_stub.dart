import 'package:flutter/material.dart';

/// Só é chamado em `kIsWeb` (import condicional troca pela implementação web).
Widget buildHtmlImgNetwork({
  required String imageUrl,
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
  Widget? loadingPlaceholder,
  Widget? errorWidget,
}) {
  assert(false, 'html_img_network_stub não deve ser usado fora da web');
  return const SizedBox.shrink();
}

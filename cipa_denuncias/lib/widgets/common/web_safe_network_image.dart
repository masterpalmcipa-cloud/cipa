import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'html_img_network_stub.dart' if (dart.library.html) 'html_img_network_web.dart' as html_img;

/// Na **web**, usa `<img>` via [HtmlElementView] (import condicional), sem XHR do Flutter —
/// assim imagens do Firebase Storage (e outros hosts) não esbarram em **CORS**.
///
/// Fora da web: [CachedNetworkImage].
class WebSafeNetworkImage extends StatelessWidget {
  const WebSafeNetworkImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.loadingPlaceholder,
    this.errorWidget,
  });

  final String imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? loadingPlaceholder;
  final Widget? errorWidget;

  @override
  Widget build(BuildContext context) {
    final fallbackError =
        errorWidget ?? Icon(Icons.broken_image_outlined, size: (height ?? width ?? 48).clamp(24, 96).toDouble());

    if (kIsWeb) {
      return html_img.buildHtmlImgNetwork(
        imageUrl: imageUrl,
        width: width,
        height: height,
        fit: fit,
        loadingPlaceholder: loadingPlaceholder,
        errorWidget: errorWidget,
      );
    }

    return CachedNetworkImage(
      imageUrl: imageUrl,
      width: width,
      height: height,
      fit: fit,
      progressIndicatorBuilder: (context, url, downloadProgress) {
        if (loadingPlaceholder != null) return loadingPlaceholder!;
        return SizedBox(
          width: width,
          height: height ?? 120,
          child: Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                value: downloadProgress.progress,
                strokeWidth: 2,
              ),
            ),
          ),
        );
      },
      errorWidget: (context, url, error) => fallbackError,
    );
  }
}

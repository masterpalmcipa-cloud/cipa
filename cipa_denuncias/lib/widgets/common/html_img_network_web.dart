// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

String _cssObjectFit(BoxFit fit) {
  switch (fit) {
    case BoxFit.fill:
      return 'fill';
    case BoxFit.contain:
      return 'contain';
    case BoxFit.cover:
      return 'cover';
    case BoxFit.fitWidth:
    case BoxFit.fitHeight:
    case BoxFit.scaleDown:
      return 'scale-down';
    case BoxFit.none:
      return 'none';
  }
}

/// Exibe a URL com `<img>` nativo: não passa pelo XHR do Flutter, evitando CORS do Storage.
Widget buildHtmlImgNetwork({
  required String imageUrl,
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
  Widget? loadingPlaceholder,
  Widget? errorWidget,
}) {
  return _HtmlImgNetwork(
    key: ValueKey(imageUrl),
    imageUrl: imageUrl,
    width: width,
    height: height,
    fit: fit,
    loadingPlaceholder: loadingPlaceholder,
    errorWidget: errorWidget,
  );
}

class _HtmlImgNetwork extends StatefulWidget {
  const _HtmlImgNetwork({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    required this.fit,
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
  State<_HtmlImgNetwork> createState() => _HtmlImgNetworkState();
}

class _HtmlImgNetworkState extends State<_HtmlImgNetwork> {
  static int _seq = 0;

  late final String _viewType;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _seq++;
    _viewType = 'cipa_html_img_${widget.imageUrl.hashCode}_$_seq';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      final img = html.ImageElement()
        ..src = widget.imageUrl
        ..style.border = 'none'
        ..style.display = 'block'
        ..style.width = '100%'
        ..style.height = '100%';
      img.style.setProperty('object-fit', _cssObjectFit(widget.fit));
      img.onError.listen((_) {
        if (mounted) setState(() => _failed = true);
      });
      return img;
    });
  }

  @override
  Widget build(BuildContext context) {
    final fallbackError = widget.errorWidget ??
        Icon(
          Icons.broken_image_outlined,
          size: (widget.height ?? widget.width ?? 48).clamp(24, 96).toDouble(),
        );

    if (_failed) return fallbackError;

    // HtmlElementView na Web exige caixa com altura finita; Column + ScrollView dá h=∞.
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;
        double w = widget.width ?? (maxW.isFinite ? maxW : 400);
        if (!w.isFinite || w <= 0) w = maxW.isFinite ? maxW : 400;
        if (w.isInfinite) w = maxW.isFinite ? maxW : 400;

        double h;
        if (widget.height != null && widget.height!.isFinite && widget.height! > 0) {
          h = widget.height!;
        } else {
          h = (w * 9 / 16).clamp(120.0, 560.0);
        }
        if (maxH.isFinite && maxH > 0 && h > maxH) {
          h = maxH;
        }

        return SizedBox(
          width: w,
          height: h,
          child: HtmlElementView(viewType: _viewType),
        );
      },
    );
  }
}

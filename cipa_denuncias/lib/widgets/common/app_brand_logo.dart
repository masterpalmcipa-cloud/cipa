import 'package:flutter/material.dart';

import '../../core/constants/app_brand_assets.dart';

/// Logo MasterPalm CIPA (PNG). Use [height] ou [width] conforme o contexto da tela.
class AppBrandLogo extends StatelessWidget {
  const AppBrandLogo({
    super.key,
    this.height = 88,
    this.width,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    this.borderRadius,
  });

  /// Splash / hero (telas largas).
  const AppBrandLogo.hero({super.key, double maxHeight = 132})
      : height = maxHeight,
        width = null,
        fit = BoxFit.contain,
        alignment = Alignment.center,
        borderRadius = null;

  /// Login, verificação de e-mail, onboarding.
  const AppBrandLogo.auth({super.key})
      : height = 92,
        width = null,
        fit = BoxFit.contain,
        alignment = Alignment.center,
        borderRadius = null;

  /// Drawer / AppBar compacto.
  const AppBrandLogo.compact({super.key})
      : height = 36,
        width = 36,
        fit = BoxFit.contain,
        alignment = Alignment.center,
        borderRadius = null;

  /// Banner / topo marketing (altura limitada, largura livre).
  const AppBrandLogo.banner({super.key, double h = 44})
      : height = h,
        width = null,
        fit = BoxFit.contain,
        alignment = Alignment.center,
        borderRadius = null;

  final double height;
  final double? width;
  final BoxFit fit;
  final Alignment alignment;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    Widget img = Image.asset(
      AppBrandAssets.logoPng,
      height: height,
      width: width,
      fit: fit,
      alignment: alignment,
      semanticLabel: 'MasterPalm CIPA',
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => Icon(Icons.shield_outlined, size: height * 0.55, color: Theme.of(context).colorScheme.primary),
    );
    if (borderRadius != null) {
      img = ClipRRect(borderRadius: borderRadius!, child: img);
    }
    return img;
  }
}

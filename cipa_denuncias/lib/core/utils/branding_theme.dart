import 'package:flutter/material.dart';

Color? parseHexColor(String? hex) {
  if (hex == null || hex.isEmpty) return null;
  var s = hex.trim();
  if (s.startsWith('#')) s = s.substring(1);
  if (s.length == 6) {
    final v = int.tryParse(s, radix: 16);
    if (v == null) return null;
    return Color(0xFF000000 | v);
  }
  if (s.length == 8) {
    final v = int.tryParse(s, radix: 16);
    if (v == null) return null;
    return Color(v);
  }
  return null;
}

/// Tema leve para o canal público (não substitui Material 3 inteiro).
ThemeData themeForPublicBranding({
  required ThemeData base,
  Color? primaria,
  Color? secundaria,
}) {
  final p = primaria ?? base.colorScheme.primary;
  final s = secundaria ?? base.colorScheme.secondary;
  return base.copyWith(
    colorScheme: base.colorScheme.copyWith(
      primary: p,
      secondary: s,
      surface: base.colorScheme.surface,
    ),
  );
}

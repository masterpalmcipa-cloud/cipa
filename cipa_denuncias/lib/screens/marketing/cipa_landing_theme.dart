import 'package:flutter/material.dart';

/// Paleta landing — **verde e branco** (identidade visual comum em SST / CIPA).
/// Nomes `blue`/`blueDeep` mantidos por compatibilidade com o código; valores são verdes.
abstract final class CipaLandingTheme {
  static const Color bg = Color(0xFFF4FBF7);
  static const Color bgElevated = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFC9E8D8);
  /// Primário (ex-azul): verde SST
  static const Color blue = Color(0xFF059669);
  static const Color blueDeep = Color(0xFF047857);
  static const Color cyanGlow = Color(0xFF34D399);
  /// Destaque secção apoio (teal, contraste com o verde principal)
  static const Color violet = Color(0xFF0D9488);
  static const Color violetDeep = Color(0xFF0F766E);
  static const Color textPrimary = Color(0xFF064E3B);
  static const Color textSecondary = Color(0xFF4B5563);
  static const Color textMuted = Color(0xFF6B7280);

  static List<BoxShadow> cardLift = [
    BoxShadow(
      color: const Color(0xFF065F46).withValues(alpha: 0.07),
      blurRadius: 24,
      offset: const Offset(0, 10),
    ),
  ];

  static List<BoxShadow> glowBlue([double opacity = 0.12]) => [
        BoxShadow(
          color: blue.withValues(alpha: opacity),
          blurRadius: 32,
          spreadRadius: -4,
        ),
      ];

  static BoxDecoration heroBackdrop() {
    return const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFF0FDF4),
          Color(0xFFE8F8EF),
        ],
      ),
    );
  }

  /// Hero com borda suave (fundo claro).
  static BoxDecoration heroPanel() {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFFFFFFF),
          Color(0xFFF0FDF4),
        ],
      ),
      border: Border.all(color: border.withValues(alpha: 0.95)),
      boxShadow: [
        ...glowBlue(0.1),
        BoxShadow(
          color: const Color(0xFF065F46).withValues(alpha: 0.06),
          blurRadius: 32,
          offset: const Offset(0, 14),
        ),
      ],
    );
  }

  static TextStyle display(BuildContext context) =>
      Theme.of(context).textTheme.displaySmall!.copyWith(
            color: textPrimary,
            fontWeight: FontWeight.w700,
            height: 1.12,
            letterSpacing: -1.2,
          );

  static TextStyle h2(BuildContext context) => Theme.of(context).textTheme.headlineMedium!.copyWith(
        color: textPrimary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
      );

  static TextStyle eyebrow(BuildContext context) => Theme.of(context).textTheme.labelSmall!.copyWith(
        color: blueDeep,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.6,
        fontSize: 11,
      );

  static TextStyle body(BuildContext context) => Theme.of(context).textTheme.bodyLarge!.copyWith(
        color: textSecondary,
        height: 1.55,
      );

  static ButtonStyle primaryCta() => FilledButton.styleFrom(
        backgroundColor: blue,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        elevation: 0,
      );

  static ButtonStyle secondaryCta() => OutlinedButton.styleFrom(
        foregroundColor: textPrimary,
        side: BorderSide(color: blue.withValues(alpha: 0.45), width: 1),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      );
}

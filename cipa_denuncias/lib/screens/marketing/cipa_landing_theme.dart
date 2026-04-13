import 'package:flutter/material.dart';

/// Paleta da landing (fundo escuro, azul destaque) — independente do tema global do app.
abstract final class CipaLandingTheme {
  static const Color bg = Color(0xFF07080C);
  static const Color bgElevated = Color(0xFF0E1017);
  static const Color surface = Color(0xFF13161F);
  static const Color border = Color(0xFF232836);
  static const Color blue = Color(0xFF3B82F6);
  static const Color blueDeep = Color(0xFF1D4ED8);
  static const Color cyanGlow = Color(0xFF22D3EE);
  /// Destaque para bloco de psicologia (contraste com o azul principal).
  static const Color violet = Color(0xFF818CF8);
  static const Color violetDeep = Color(0xFF4F46E5);
  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);

  static List<BoxShadow> cardLift = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.45),
      blurRadius: 28,
      offset: const Offset(0, 14),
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
          Color(0xFF0A0C12),
          Color(0xFF05060A),
        ],
      ),
    );
  }

  /// Hero com borda suave e profundidade (landing).
  static BoxDecoration heroPanel() {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF0A0C12),
          Color(0xFF05060A),
        ],
      ),
      border: Border.all(color: border.withValues(alpha: 0.88)),
      boxShadow: [
        ...glowBlue(0.14),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.48),
          blurRadius: 40,
          offset: const Offset(0, 20),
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
        color: blue,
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
        side: const BorderSide(color: border, width: 1),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      );
}

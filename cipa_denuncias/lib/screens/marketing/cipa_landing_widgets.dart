import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/app_download_launcher.dart';
import '../../core/utils/launch_external_uri.dart';
import '../../models/marketing_site_config.dart';
import 'cipa_landing_theme.dart';

class CipaLandingHeader extends StatelessWidget {
  const CipaLandingHeader({
    super.key,
    required this.onNavTap,
    required this.onDemo,
    required this.onAccess,
    required this.scrolled,
  });

  final void Function(String sectionId) onNavTap;
  final VoidCallback onDemo;
  final VoidCallback onAccess;
  final bool scrolled;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final isCompact = w < 900;

    return AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(horizontal: isCompact ? 16 : 32, vertical: 14),
        decoration: BoxDecoration(
          color: scrolled ? Colors.white.withValues(alpha: 0.92) : Colors.transparent,
          border: Border(bottom: BorderSide(color: scrolled ? CipaLandingTheme.border : Colors.transparent)),
          boxShadow: scrolled
              ? [BoxShadow(color: CipaLandingTheme.blueDeep.withValues(alpha: 0.08), blurRadius: 16, offset: const Offset(0, 4))]
              : null,
        ),
        child: Row(
          children: [
            InkWell(
              onTap: () => onNavTap('hero'),
              borderRadius: BorderRadius.circular(8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: CipaLandingTheme.border),
                      color: Colors.white,
                    ),
                    child: const Text(
                      'MasterPalm',
                      style: TextStyle(
                        color: CipaLandingTheme.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: CipaLandingTheme.blue.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: CipaLandingTheme.blue.withValues(alpha: 0.45)),
                    ),
                    child: const Text(
                      'CIPA',
                      style: TextStyle(
                        color: CipaLandingTheme.blue,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!isCompact) ...[
              const Spacer(),
              _NavLink(label: 'Funcionalidades', onTap: () => onNavTap('funcionalidades')),
              _NavLink(label: 'Como funciona', onTap: () => onNavTap('como-funciona')),
              _NavLink(label: 'Benefícios', onTap: () => onNavTap('beneficios')),
              _NavLink(label: 'Psicologia', onTap: () => onNavTap('psicologia')),
              _NavLink(label: 'Planos', onTap: () => onNavTap('planos')),
              _NavLink(label: 'Segurança', onTap: () => onNavTap('seguranca')),
              _NavLink(label: 'FAQ', onTap: () => onNavTap('faq')),
              _NavLink(label: 'Contato', onTap: () => onNavTap('contato')),
              const SizedBox(width: 16),
              OutlinedButton(
                onPressed: onDemo,
                style: CipaLandingTheme.secondaryCta(),
                child: const Text('Solicitar demonstração'),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: onAccess,
                style: CipaLandingTheme.primaryCta(),
                child: const Text('Acessar sistema'),
              ),
            ] else ...[
              const Spacer(),
              FilledButton(
                onPressed: onDemo,
                style: CipaLandingTheme.primaryCta(),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('Demo'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: CipaLandingTheme.textPrimary,
                  side: BorderSide(color: CipaLandingTheme.border),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => _openDrawer(context, onNavTap, onDemo, onAccess),
                icon: const Icon(Icons.menu_rounded),
              ),
            ],
          ],
        ),
    );
  }

  static void _openDrawer(
    BuildContext context,
    void Function(String id) onNavTap,
    VoidCallback onDemo,
    VoidCallback onAccess,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Navegação',
                style: TextStyle(
                  color: CipaLandingTheme.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 12),
              _SheetTile('Funcionalidades', () => onNavTap('funcionalidades')),
              _SheetTile('Como funciona', () => onNavTap('como-funciona')),
              _SheetTile('Benefícios', () => onNavTap('beneficios')),
              _SheetTile('Psicologia', () => onNavTap('psicologia')),
              _SheetTile('Planos', () => onNavTap('planos')),
              _SheetTile('Segurança', () => onNavTap('seguranca')),
              _SheetTile('FAQ', () => onNavTap('faq')),
              _SheetTile('Contato', () => onNavTap('contato')),
              const Divider(color: CipaLandingTheme.border),
              ListTile(
                title: const Text('Solicitar demonstração', style: TextStyle(color: CipaLandingTheme.blueDeep)),
                onTap: () {
                  Navigator.pop(ctx);
                  onDemo();
                },
              ),
              ListTile(
                title: const Text('Acessar sistema', style: TextStyle(color: CipaLandingTheme.textPrimary)),
                onTap: () {
                  Navigator.pop(ctx);
                  onAccess();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetTile extends StatelessWidget {
  const _SheetTile(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(label, style: const TextStyle(color: CipaLandingTheme.textSecondary)),
      trailing: const Icon(Icons.chevron_right, color: CipaLandingTheme.textMuted),
      onTap: () {
        Navigator.pop(context);
        onTap();
      },
    );
  }
}

class _NavLink extends StatelessWidget {
  const _NavLink({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: CipaLandingTheme.blueDeep,
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13)),
      ),
    );
  }
}

class CipaGlowOrbs extends StatelessWidget {
  const CipaGlowOrbs({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            right: -80,
            top: -100,
            child: Container(
              width: 420,
              height: 420,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    CipaLandingTheme.blue.withValues(alpha: 0.22),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: -120,
            bottom: 80,
            child: Container(
              width: 360,
              height: 360,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    CipaLandingTheme.cyanGlow.withValues(alpha: 0.12),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CipaFeatureCard extends StatelessWidget {
  const CipaFeatureCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.accentColor,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color? accentColor;
  /// Menos padding (ex.: lista em coluna única no telemóvel).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final Color ac = accentColor ?? CipaLandingTheme.blue;
    final pad = compact ? 16.0 : 20.0;
    return Container(
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: CipaLandingTheme.surface,
        border: Border.all(color: CipaLandingTheme.border),
        boxShadow: CipaLandingTheme.cardLift,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  ac.withValues(alpha: 0.22),
                  ac.withValues(alpha: 0.07),
                ],
              ),
              border: Border.all(color: ac.withValues(alpha: 0.35)),
            ),
            child: Icon(icon, color: ac, size: 22),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              color: CipaLandingTheme.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(
              color: CipaLandingTheme.textSecondary,
              height: 1.45,
              fontSize: 13.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Título de secção com eyebrow opcional (landing).
class CipaLandingSectionTitle extends StatelessWidget {
  const CipaLandingSectionTitle({
    super.key,
    this.eyebrow,
    required this.title,
    this.subtitle,
    this.textAlign = TextAlign.start,
  });

  final String? eyebrow;
  final String title;
  final String? subtitle;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final align =
        textAlign == TextAlign.center ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    return Column(
      crossAxisAlignment: align,
      children: [
        if (eyebrow != null && eyebrow!.trim().isNotEmpty) ...[
          Text(eyebrow!, style: CipaLandingTheme.eyebrow(context), textAlign: textAlign),
          const SizedBox(height: 10),
        ],
        Text(title, style: CipaLandingTheme.h2(context), textAlign: textAlign),
        if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(subtitle!, style: CipaLandingTheme.body(context), textAlign: textAlign),
        ],
      ],
    );
  }
}

/// Card de preço na landing (textos vindos do produto / enum comercial).
class CipaPricingCard extends StatelessWidget {
  const CipaPricingCard({
    super.key,
    required this.title,
    required this.priceLine,
    required this.description,
    this.badge,
    this.highlight = false,
  });

  final String title;
  final String priceLine;
  final String description;
  final String? badge;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: highlight
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  CipaLandingTheme.blueDeep.withValues(alpha: 0.42),
                  CipaLandingTheme.surface,
                ],
              )
            : null,
        color: highlight ? null : CipaLandingTheme.surface,
        border: Border.all(
          color: highlight ? CipaLandingTheme.blue.withValues(alpha: 0.55) : CipaLandingTheme.border,
          width: highlight ? 1.5 : 1,
        ),
        boxShadow: highlight ? CipaLandingTheme.glowBlue(0.2) : CipaLandingTheme.cardLift,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (badge != null && badge!.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: CipaLandingTheme.cyanGlow.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: CipaLandingTheme.cyanGlow.withValues(alpha: 0.35)),
              ),
              child: Text(
                badge!,
                style: const TextStyle(
                  color: CipaLandingTheme.cyanGlow,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          Text(
            title,
            style: const TextStyle(
              color: CipaLandingTheme.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 17,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            priceLine,
            style: TextStyle(
              color: highlight ? CipaLandingTheme.textPrimary : CipaLandingTheme.blue,
              fontWeight: FontWeight.w800,
              fontSize: 22,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            description,
            style: const TextStyle(
              color: CipaLandingTheme.textSecondary,
              height: 1.45,
              fontSize: 13.5,
            ),
          ),
        ],
      ),
    );
  }
}

class CipaStepChip extends StatelessWidget {
  const CipaStepChip({super.key, required this.index, required this.text});

  final int index;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [CipaLandingTheme.blue, CipaLandingTheme.blueDeep],
            ),
            boxShadow: [
              BoxShadow(
                color: CipaLandingTheme.blue.withValues(alpha: 0.35),
                blurRadius: 12,
              ),
            ],
          ),
          child: Text(
            '$index',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              text,
              style: const TextStyle(
                color: CipaLandingTheme.textSecondary,
                height: 1.45,
                fontSize: 15,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class CipaFooter extends StatelessWidget {
  const CipaFooter({super.key, required this.config});

  /// Configuração efetiva (já com padrões aplicados).
  final MarketingSiteConfig config;

  @override
  Widget build(BuildContext context) {
    final y = DateTime.now().year;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width < 600 ? 20 : 32,
        vertical: 40,
      ),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: CipaLandingTheme.blue.withValues(alpha: 0.35))),
        color: CipaLandingTheme.blueDeep,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'MasterPalm CIPA',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                ),
                child: const Text(
                  'Canal corporativo',
                  style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 20,
            runSpacing: 12,
            children: [
              _FootLink(
                'Acompanhar denúncia',
                onTap: () => context.go('/acompanhar'),
              ),
              _FootLink(
                'Privacidade (LGPD)',
                onTap: () => context.go('/privacidade'),
              ),
              _FootLink(
                'Termos de uso',
                onTap: () => context.go('/termos'),
              ),
              _FootLink(
                'Contato',
                onTap: () => launchExternalUri(Uri.parse(config.mailtoContatoUri)),
              ),
              _FootLink(
                'MasterPalm',
                onTap: () => launchExternalUri(Uri.parse(config.urlSiteMasterpalm)),
              ),
              if (config.temDownloadAppAndroid)
                _FootLink(
                  'App Android',
                  onTap: () async {
                    await launchAppDownload(Uri.tryParse(config.urlDownloadAppAndroid.trim()));
                  },
                ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            'Canal de denúncias internas com protocolo, gestão e rastreabilidade para empresas que levam CIPA e compliance a sério.',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5, height: 1.5),
          ),
          const SizedBox(height: 16),
          Text(
            '© $y MasterPalm. Todos os direitos reservados.',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _FootLink extends StatelessWidget {
  const _FootLink(this.label, {required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.95),
            fontSize: 13,
            decoration: TextDecoration.underline,
            decorationColor: Colors.white.withValues(alpha: 0.5),
          ),
        ),
      ),
    );
  }
}

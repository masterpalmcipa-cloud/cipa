import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/app_download_launcher.dart';
import '../../core/utils/launch_external_uri.dart';
import '../../models/marketing_site_config.dart';
import '../../models/plano_contrato_admin.dart';
import '../../providers/providers.dart';
import '../../widgets/common/app_brand_logo.dart';
import 'cipa_landing_theme.dart';
import 'cipa_landing_widgets.dart';

/// Landing pública MasterPalm CIPA — rota `/` na web.
class CipaLandingScreen extends ConsumerStatefulWidget {
  const CipaLandingScreen({super.key});

  @override
  ConsumerState<CipaLandingScreen> createState() => _CipaLandingScreenState();
}

class _CipaLandingScreenState extends ConsumerState<CipaLandingScreen> {
  final _scroll = ScrollController();
  bool _headerScrolled = false;

  final _keys = <String, GlobalKey>{
    'hero': GlobalKey(),
    'funcionalidades': GlobalKey(),
    'como-funciona': GlobalKey(),
    'beneficios': GlobalKey(),
    'psicologia': GlobalKey(),
    'planos': GlobalKey(),
    'seguranca': GlobalKey(),
    'empresas': GlobalKey(),
    'faq': GlobalKey(),
    'contato': GlobalKey(),
  };

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  void _onScroll() {
    final v = _scroll.offset > 32;
    if (v != _headerScrolled) setState(() => _headerScrolled = v);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _scrollTo(String id) {
    final k = _keys[id];
    final ctx = k?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        alignment: 0.08,
      );
    }
  }

  Future<void> _demo(MarketingSiteConfig cfg) async {
    await launchExternalUri(Uri.parse(cfg.whatsappDemonstracaoUrl));
  }

  Future<void> _downloadAndroid(MarketingSiteConfig cfg) async {
    final u = cfg.urlDownloadAppAndroid.trim();
    if (u.isEmpty) return;
    await launchAppDownload(Uri.tryParse(u));
  }

  void _access() => context.go('/admin/login');

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(marketingSiteConfigStreamProvider).when(
          data: (c) => c,
          loading: () => const MarketingSiteConfig().effective,
          error: (_, __) => const MarketingSiteConfig().effective,
        );

    final maxW = 1180.0;
    final pad = MediaQuery.sizeOf(context).width < 720 ? 20.0 : 32.0;

    return Theme(
      data: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: CipaLandingTheme.bg,
        dividerColor: CipaLandingTheme.border,
      ),
      child: Scaffold(
        backgroundColor: CipaLandingTheme.bg,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CipaLandingHeader(
              scrolled: _headerScrolled,
              onNavTap: _scrollTo,
              onDemo: () => _demo(cfg),
              onAccess: _access,
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxW),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: pad),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _hero(context, pad, cfg),
                          const SizedBox(height: 56),
                          KeyedSubtree(
                            key: _keys['funcionalidades'],
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const CipaLandingSectionTitle(
                                  eyebrow: 'PRODUTO',
                                  title: 'Funcionalidades',
                                  subtitle:
                                      'Tudo o que você precisa para um canal interno profissional.',
                                ),
                                const SizedBox(height: 28),
                                _featuresGrid(context),
                              ],
                            ),
                          ),
                          const SizedBox(height: 72),
                          KeyedSubtree(
                            key: _keys['como-funciona'],
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const CipaLandingSectionTitle(
                                  eyebrow: 'FLUXO',
                                  title: 'Como funciona',
                                  subtitle: 'Um fluxo claro, do registro ao histórico centralizado.',
                                ),
                                const SizedBox(height: 28),
                                _howItWorks(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 72),
                          KeyedSubtree(
                            key: _keys['beneficios'],
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const CipaLandingSectionTitle(
                                  eyebrow: 'VALOR',
                                  title: 'Benefícios',
                                  subtitle:
                                      'Mais controle, mais clareza e mais credibilidade para a empresa.',
                                ),
                                const SizedBox(height: 24),
                                _benefits(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 72),
                          KeyedSubtree(
                            key: _keys['psicologia'],
                            child: _psychologySection(context),
                          ),
                          const SizedBox(height: 72),
                          KeyedSubtree(
                            key: _keys['planos'],
                            child: _plansSection(context, cfg),
                          ),
                          const SizedBox(height: 72),
                          KeyedSubtree(
                            key: _keys['seguranca'],
                            child: _securityBlock(),
                          ),
                          const SizedBox(height: 72),
                          KeyedSubtree(
                            key: _keys['empresas'],
                            child: _enterpriseBlock(),
                          ),
                          const SizedBox(height: 72),
                          KeyedSubtree(
                            key: _keys['faq'],
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const CipaLandingSectionTitle(
                                  eyebrow: 'DÚVIDAS',
                                  title: 'Perguntas frequentes',
                                  subtitle: 'Respostas objetivas para gestores, RH e compliance.',
                                ),
                                const SizedBox(height: 16),
                                _faq(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 72),
                          KeyedSubtree(
                            key: _keys['contato'],
                            child: _contactCta(cfg),
                          ),
                          const SizedBox(height: 48),
                          _finalCta(context, cfg),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            CipaFooter(config: cfg),
          ],
        ),
      ),
    );
  }

  Widget _hero(BuildContext context, double pad, MarketingSiteConfig cfg) {
    return KeyedSubtree(
      key: _keys['hero'],
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned.fill(child: CipaGlowOrbs()),
          Container(
            width: double.infinity,
            clipBehavior: Clip.antiAlias,
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 56),
            decoration: CipaLandingTheme.heroPanel(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: AppBrandLogo.hero(
                    maxHeight: MediaQuery.sizeOf(context).width < 600 ? 100 : 128,
                  ),
                ),
                const SizedBox(height: 20),
                if (cfg.heroImageUrl.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        Image.network(
                          cfg.heroImageUrl,
                          height: 220,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        ),
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.white.withValues(alpha: 0.05),
                                  CipaLandingTheme.bg.withValues(alpha: 0.96),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: CipaLandingTheme.border),
                    color: CipaLandingTheme.blue.withValues(alpha: 0.08),
                  ),
                  child: Text(
                    cfg.heroBadgeText,
                    style: const TextStyle(
                      color: CipaLandingTheme.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  cfg.heroTitle,
                  style: CipaLandingTheme.display(context).copyWith(fontSize: pad < 24 ? 28 : 38),
                ),
                const SizedBox(height: 18),
                Text(
                  cfg.heroSubtitle,
                  style: CipaLandingTheme.body(context).copyWith(fontSize: pad < 24 ? 15 : 17),
                ),
                const SizedBox(height: 28),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FilledButton(
                      onPressed: () => _demo(cfg),
                      style: CipaLandingTheme.primaryCta(),
                      child: const Text('Solicitar demonstração'),
                    ),
                    OutlinedButton(
                      onPressed: _access,
                      style: CipaLandingTheme.secondaryCta(),
                      child: const Text('Acessar sistema'),
                    ),
                    if (cfg.temDownloadAppAndroid)
                      OutlinedButton.icon(
                        onPressed: () => _downloadAndroid(cfg),
                        style: CipaLandingTheme.secondaryCta(),
                        icon: const Icon(Icons.android_rounded, size: 20),
                        label: const Text('App Android'),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  cfg.heroTagline,
                  style: const TextStyle(
                    color: CipaLandingTheme.textMuted,
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _featuresGrid(BuildContext context) {
    final items = [
          (
            Icons.shield_outlined,
            'Anônima ou identificada',
            'O colaborador escolhe como registrar, com foco em sigilo e clareza do relato.',
          ),
          (
            Icons.tag_outlined,
            'Protocolo oficial',
            'Cada caso recebe identificação para acompanhamento e rastreabilidade interna.',
          ),
          (
            Icons.dashboard_customize_outlined,
            'Painel administrativo',
            'Visão centralizada de status, prioridades e responsáveis.',
          ),
          (
            Icons.timeline_outlined,
            'Acompanhamento por status',
            'A empresa acompanha etapas e decisões com histórico estruturado.',
          ),
          (
            Icons.history_edu_outlined,
            'Histórico completo',
            'Linha do tempo das tratativas para auditoria e governança.',
          ),
          (
            Icons.apartment_outlined,
            'Empresa e unidades',
            'Organização por empresa e unidade para operações multi-site.',
          ),
          (
            Icons.attach_file_outlined,
            'Anexos e evidências',
            'Suporte a material de apoio quando a política interna permitir.',
          ),
          (
            Icons.fact_check_outlined,
            'Rastreabilidade das tratativas',
            'Registro de andamentos para transparência interna controlada.',
          ),
        ];

    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final cross = w >= 1000
            ? 4
            : w >= 720
                ? 2
                : 1;
        final gap = 14.0;
        final compact = w < 720;
        // Wrap + largura fixa evita células Grid com altura excessiva no mobile.
        final cardW = cross > 1 ? (w - gap * (cross - 1)) / cross : w;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          alignment: WrapAlignment.start,
          children: [
            for (final it in items)
              SizedBox(
                width: cardW,
                child: CipaFeatureCard(
                  icon: it.$1,
                  title: it.$2,
                  description: it.$3,
                  compact: compact,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _howItWorks() {
    const steps = [
      'Colaborador registra a denúncia pelo canal público da empresa.',
      'O sistema gera protocolo e organiza o caso para tratamento.',
      'Responsáveis internos recebem e acompanham no painel administrativo.',
      'Tratativas e decisões são registradas com histórico auditável.',
      'Informações ficam centralizadas por empresa/unidade, com acesso controlado.',
    ];
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: CipaLandingTheme.surface,
        border: Border.all(color: CipaLandingTheme.border),
        boxShadow: CipaLandingTheme.cardLift,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0) const SizedBox(height: 18),
            CipaStepChip(index: i + 1, text: steps[i]),
          ],
        ],
      ),
    );
  }

  Widget _benefits() {
    final lines = [
      'Mais segurança no processo e na governança das tratativas.',
      'Centralização das informações e redução de ruído operacional.',
      'Melhor organização entre RH, CIPA, SST e compliance.',
      'Maior credibilidade perante colaboradores e liderança.',
      'Controle das etapas com histórico e responsáveis definidos.',
      'Facilidade de acompanhamento para gestores autorizados.',
      'Gestão da CIPA com ferramentas adequadas ao contexto corporativo.',
    ];
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final t in lines)
          Container(
            width: 340,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: CipaLandingTheme.blue.withValues(alpha: 0.22)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  CipaLandingTheme.bgElevated,
                  CipaLandingTheme.surface.withValues(alpha: 0.65),
                ],
              ),
              boxShadow: CipaLandingTheme.cardLift,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.check_circle_outline, color: CipaLandingTheme.blue, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    t,
                    style: const TextStyle(color: CipaLandingTheme.textSecondary, height: 1.4, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _psychologySection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CipaLandingSectionTitle(
          eyebrow: 'PESSOAS',
          title: 'Apoio psicológico integrado',
          subtitle:
              'Um canal dedicado no mesmo ecossistema da denúncia — separado do protocolo de relatos, focado em escuta e apoio emocional institucional.',
        ),
        const SizedBox(height: 28),
        Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                CipaLandingTheme.violet.withValues(alpha: 0.12),
                CipaLandingTheme.surface,
              ],
            ),
            border: Border.all(color: CipaLandingTheme.violet.withValues(alpha: 0.35)),
            boxShadow: [
              BoxShadow(
                color: CipaLandingTheme.violet.withValues(alpha: 0.08),
                blurRadius: 28,
                spreadRadius: -2,
              ),
              ...CipaLandingTheme.glowBlue(0.05),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(
                        colors: [
                          CipaLandingTheme.violet.withValues(alpha: 0.28),
                          CipaLandingTheme.violetDeep.withValues(alpha: 0.14),
                        ],
                      ),
                      border: Border.all(color: CipaLandingTheme.violet.withValues(alpha: 0.45)),
                    ),
                    child: const Icon(Icons.psychology_alt_rounded, color: CipaLandingTheme.violet, size: 32),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Escuta anônima no canal público da empresa',
                          style: CipaLandingTheme.h2(context).copyWith(fontSize: 20),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Os colaboradores acessam pelo mesmo contexto do canal de denúncias (link ou QR Code da empresa), em fluxo próprio, sem misturar com protocolos de denúncia.',
                          style: CipaLandingTheme.body(context),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const _PsicoBullet(
                icon: Icons.hub_outlined,
                text:
                    'Tratativas e notificações separadas: a equipe interna e a CIPA acompanham sessões de apoio no painel administrativo, com trilha própria.',
              ),
              const _PsicoBullet(
                icon: Icons.lock_outline_rounded,
                text:
                    'Retorno com protocolo e PIN quando configurado — alinhado ao mesmo rigor de sigilo do restante da solução.',
              ),
              const _PsicoBullet(
                icon: Icons.smart_toy_outlined,
                text:
                    'Assistente institucional opcional (IA) e mensagens de boas-vindas personalizáveis por empresa, conforme política interna.',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _plansSection(BuildContext context, MarketingSiteConfig cfg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CipaLandingSectionTitle(
          eyebrow: 'ASSINATURA',
          title: 'Planos pensados para operação contínua',
          subtitle:
              'Comece com teste completo de 7 dias. Depois, escolha a periodicidade que combina com o seu fluxo — pagamento via Mercado Pago nos planos pagos.',
        ),
        const SizedBox(height: 28),
        LayoutBuilder(
          builder: (context, c) {
            final mw = c.maxWidth;
            final cross = mw >= 1100
                ? 4
                : mw >= 720
                    ? 2
                    : 1;
            return GridView.count(
              crossAxisCount: cross,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 18,
              crossAxisSpacing: 18,
              childAspectRatio: cross == 4 ? 0.76 : cross == 2 ? 0.82 : 1.02,
              children: [
                for (final p in PlanoContratoAdmin.values)
                  CipaPricingCard(
                    title: p.labelComercial,
                    priceLine: p.precoLinhaComercial ?? '7 dias · teste completo',
                    description: p.cadastroFraseComercial,
                    badge: p.cadastroDestaqueMelhorCustoBeneficio
                        ? 'Melhor custo-benefício'
                        : p.cadastroDestaqueEconomiaVsMensal
                            ? 'Economia vs. mensal'
                            : p == PlanoContratoAdmin.free
                                ? 'Para avaliar'
                                : null,
                    highlight: p.cadastroDestaqueMelhorCustoBeneficio,
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: CipaLandingTheme.border),
            color: CipaLandingTheme.bgElevated,
            boxShadow: CipaLandingTheme.cardLift,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Valores e condições comerciais alinhados ao cadastro do painel. Após o teste, a assinatura libera denúncias, apoio psicológico e demais funções.',
                style: CipaLandingTheme.body(context).copyWith(fontSize: 14),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton(
                    onPressed: _access,
                    style: CipaLandingTheme.primaryCta(),
                    child: const Text('Criar conta e escolher plano'),
                  ),
                  OutlinedButton(
                    onPressed: () => _demo(cfg),
                    style: CipaLandingTheme.secondaryCta(),
                    child: const Text('Falar com vendas'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _securityBlock() {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            CipaLandingTheme.blueDeep.withValues(alpha: 0.35),
            CipaLandingTheme.surface,
          ],
        ),
        border: Border.all(color: CipaLandingTheme.blue.withValues(alpha: 0.35)),
        boxShadow: CipaLandingTheme.cardLift,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CipaLandingSectionTitle(
            eyebrow: 'CONFIANÇA',
            title: 'Segurança e sigilo',
            subtitle:
                'Confiança é base do canal interno. O MasterPalm CIPA foi pensado para ambiente corporativo.',
          ),
          const SizedBox(height: 20),
          const _Bullet('Sigilo das informações conforme políticas e perfis de acesso.'),
          const _Bullet('Denúncia anônima quando a empresa habilitar essa modalidade.'),
          const _Bullet('Rastreabilidade interna das tratativas para governança.'),
          const _Bullet('Acesso controlado ao painel administrativo.'),
          const _Bullet('Histórico de andamento para suporte à tomada de decisão.'),
          const _Bullet('Estrutura profissional — não é apenas um formulário solto na intranet.'),
        ],
      ),
    );
  }

  Widget _enterpriseBlock() {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: CipaLandingTheme.surface,
        border: Border.all(color: CipaLandingTheme.border),
        boxShadow: CipaLandingTheme.cardLift,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CipaLandingSectionTitle(
            eyebrow: 'EMPRESAS',
            title: 'Para empresas, RH e compliance',
            subtitle: 'Profissionalize o canal interno com padrão, histórico e indicadores de gestão.',
          ),
          const SizedBox(height: 16),
          Text(
            'O MasterPalm CIPA vai além do registro: reúne fluxo, responsáveis, status e trilha de tratativas em um só lugar. '
            'Isso facilita auditorias internas, alinhamento com políticas de integridade e comunicação clara com a CIPA — '
            'com a seriedade que empresas de médio e grande porte esperam.',
            style: CipaLandingTheme.body(context),
          ),
        ],
      ),
    );
  }

  Widget _faq() {
    final qa = [
      (
        'É possível fazer denúncia anônima?',
        'Sim, quando a empresa configurar o canal para aceitar relatos sem identificação, mantendo o protocolo e o fluxo interno.',
      ),
      (
        'O apoio psicológico substitui a denúncia?',
        'Não. É um canal separado no mesmo ecossistema, focado em escuta e apoio emocional institucional, sem misturar com o protocolo de denúncias.',
      ),
      (
        'O sistema gera protocolo?',
        'Sim. Cada registro pode ser acompanhado com identificação de protocolo, conforme a política da empresa.',
      ),
      (
        'É possível acompanhar o andamento?',
        'Sim. O painel administrativo concentra status, histórico e tratativas para equipes autorizadas.',
      ),
      (
        'O sistema funciona na web?',
        'Sim. Interface web responsiva, adequada a desktops e dispositivos móveis.',
      ),
      (
        'Posso usar em mais de uma unidade?',
        'Sim. Há organização por empresa e unidade para operações com várias filiais ou setores.',
      ),
      (
        'O acesso é controlado?',
        'Sim. O acesso administrativo é restrito a perfis autorizados da organização.',
      ),
      (
        'É possível adaptar para empresas diferentes?',
        'Sim. A solução foi desenhada para contextos corporativos distintos, respeitando configurações e políticas internas.',
      ),
    ];

    return Column(
      children: [
        for (final q in qa)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                collapsedShape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: CipaLandingTheme.border),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: CipaLandingTheme.border),
                ),
                backgroundColor: CipaLandingTheme.surface,
                collapsedBackgroundColor: CipaLandingTheme.bgElevated,
                title: Text(
                  q.$1,
                  style: const TextStyle(
                    color: CipaLandingTheme.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        q.$2,
                        style: const TextStyle(
                          color: CipaLandingTheme.textSecondary,
                          height: 1.5,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _contactCta(MarketingSiteConfig cfg) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CipaLandingTheme.border),
        color: CipaLandingTheme.bgElevated,
        boxShadow: CipaLandingTheme.cardLift,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CipaLandingSectionTitle(
            eyebrow: 'CONTATO',
            title: 'Contato',
            subtitle: 'Fale com a equipe MasterPalm sobre implantação, integração e melhores práticas.',
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              OutlinedButton.icon(
                onPressed: () => launchExternalUri(Uri.parse(cfg.mailtoContatoUri)),
                style: CipaLandingTheme.secondaryCta(),
                icon: const Icon(Icons.mail_outline, size: 18),
                label: const Text('Enviar e-mail'),
              ),
              if (cfg.temDownloadAppAndroid)
                OutlinedButton.icon(
                  onPressed: () => _downloadAndroid(cfg),
                  style: CipaLandingTheme.secondaryCta(),
                  icon: const Icon(Icons.android_rounded, size: 18),
                  label: const Text('Baixar app Android'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _finalCta(BuildContext context, MarketingSiteConfig cfg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          colors: [
            CipaLandingTheme.blue.withValues(alpha: 0.2),
            CipaLandingTheme.surface,
          ],
        ),
        border: Border.all(color: CipaLandingTheme.blue.withValues(alpha: 0.35)),
        boxShadow: [...CipaLandingTheme.glowBlue(0.12), ...CipaLandingTheme.cardLift],
      ),
      child: Column(
        children: [
          Text(
            'Pronto para elevar o padrão do seu canal de denúncias?',
            textAlign: TextAlign.center,
            style: CipaLandingTheme.h2(context).copyWith(fontSize: 22),
          ),
          const SizedBox(height: 12),
          Text(
            'Agende uma demonstração e veja como o MasterPalm CIPA organiza protocolo, tratativas e conformidade em um ambiente único.',
            textAlign: TextAlign.center,
            style: CipaLandingTheme.body(context),
          ),
          const SizedBox(height: 22),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton(
                onPressed: () => _demo(cfg),
                style: CipaLandingTheme.primaryCta(),
                child: const Text('Solicitar demonstração'),
              ),
              OutlinedButton(
                onPressed: _access,
                style: CipaLandingTheme.secondaryCta(),
                child: const Text('Acessar sistema'),
              ),
              if (cfg.temDownloadAppAndroid)
                OutlinedButton.icon(
                  onPressed: () => _downloadAndroid(cfg),
                  style: CipaLandingTheme.secondaryCta(),
                  icon: const Icon(Icons.android_rounded, size: 20),
                  label: const Text('App Android'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.verified_outlined, color: CipaLandingTheme.blue, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: CipaLandingTheme.textSecondary, height: 1.45, fontSize: 14.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _PsicoBullet extends StatelessWidget {
  const _PsicoBullet({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: CipaLandingTheme.violet, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: CipaLandingTheme.textSecondary, height: 1.5, fontSize: 14.5),
            ),
          ),
        ],
      ),
    );
  }
}

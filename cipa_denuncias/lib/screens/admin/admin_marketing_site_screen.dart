import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/masterpalm_dono.dart';
import '../../core/constants/marketing_urls.dart';
import '../../models/marketing_site_config.dart';
import '../../providers/providers.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/loading_view.dart';
import '../../widgets/common/user_facing_async_error.dart';

/// Edição do conteúdo público da landing (`config/marketing_site`) — **somente dono MasterPalm**.
class AdminMarketingSiteScreen extends ConsumerStatefulWidget {
  const AdminMarketingSiteScreen({super.key});

  @override
  ConsumerState<AdminMarketingSiteScreen> createState() => _AdminMarketingSiteScreenState();
}

/// Preenche o campo "número" a partir do documento bruto (número novo ou URL legada wa.me).
String marketingWhatsappNumeroParaCampo(MarketingSiteConfig raw) {
  final n = raw.whatsappDemonstracaoNumero.trim();
  if (n.isNotEmpty) return n;
  final legacy = raw.whatsappDemonstracaoUrl.trim();
  if (legacy.isEmpty) return '';
  final uri = Uri.tryParse(legacy);
  if (uri == null) return '';
  if (uri.host == 'wa.me' || uri.host == 'api.whatsapp.com') {
    if (uri.pathSegments.isNotEmpty) {
      return uri.pathSegments.first.replaceAll(RegExp(r'\D'), '');
    }
    final phone = uri.queryParameters['phone'];
    if (phone != null && phone.isNotEmpty) {
      return phone.replaceAll(RegExp(r'\D'), '');
    }
  }
  return '';
}

class _AdminMarketingSiteScreenState extends ConsumerState<AdminMarketingSiteScreen> {
  final _badge = TextEditingController();
  final _title = TextEditingController();
  final _subtitle = TextEditingController();
  final _tagline = TextEditingController();
  final _heroImage = TextEditingController();
  final _whatsapp = TextEditingController();
  final _email = TextEditingController();
  final _emailSubject = TextEditingController();
  final _termos = TextEditingController();
  final _siteMp = TextEditingController();
  final _androidDownload = TextEditingController();

  bool _filled = false;
  bool _saving = false;

  @override
  void dispose() {
    _badge.dispose();
    _title.dispose();
    _subtitle.dispose();
    _tagline.dispose();
    _heroImage.dispose();
    _whatsapp.dispose();
    _email.dispose();
    _emailSubject.dispose();
    _termos.dispose();
    _siteMp.dispose();
    _androidDownload.dispose();
    super.dispose();
  }

  void _apply(MarketingSiteConfig raw) {
    final e = raw.effective;
    _badge.text = raw.heroBadgeText.trim().isEmpty ? e.heroBadgeText : raw.heroBadgeText;
    _title.text = raw.heroTitle.trim().isEmpty ? e.heroTitle : raw.heroTitle;
    _subtitle.text = raw.heroSubtitle.trim().isEmpty ? e.heroSubtitle : raw.heroSubtitle;
    _tagline.text = raw.heroTagline.trim().isEmpty ? e.heroTagline : raw.heroTagline;
    _heroImage.text = raw.heroImageUrl;
    _whatsapp.text = marketingWhatsappNumeroParaCampo(raw);
    _email.text = raw.emailContato.trim().isEmpty ? e.emailContato : raw.emailContato;
    _emailSubject.text = raw.emailAssunto.trim().isEmpty ? e.emailAssunto : raw.emailAssunto;
    _termos.text = raw.urlTermosUso.trim().isEmpty ? e.urlTermosUso : raw.urlTermosUso;
    _siteMp.text = raw.urlSiteMasterpalm.trim().isEmpty ? e.urlSiteMasterpalm : raw.urlSiteMasterpalm;
    _androidDownload.text =
        raw.urlDownloadAppAndroid.trim().isEmpty ? e.urlDownloadAppAndroid : raw.urlDownloadAppAndroid;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final cfg = MarketingSiteConfig(
        heroBadgeText: _badge.text.trim(),
        heroTitle: _title.text.trim(),
        heroSubtitle: _subtitle.text.trim(),
        heroTagline: _tagline.text.trim(),
        heroImageUrl: _heroImage.text.trim(),
        whatsappDemonstracaoNumero: _whatsapp.text.trim(),
        whatsappDemonstracaoUrl: '',
        emailContato: _email.text.trim(),
        emailAssunto: _emailSubject.text.trim(),
        urlTermosUso: _termos.text.trim(),
        urlSiteMasterpalm: _siteMp.text.trim(),
        urlDownloadAppAndroid: _androidDownload.text.trim(),
      );
      await ref.read(usuarioAdminMasterRepositoryProvider).salvarMarketingSite(cfg);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Site público atualizado. A landing refletirá em instantes.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao salvar: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;
    final authEmail = ref.watch(firebaseAuthProvider).currentUser?.email;
    final pode = usuario != null &&
        (usuario.isDonoApp || MasterpalmDono.matchesEmail(authEmail));

    if (!pode) {
      return Scaffold(
        appBar: AppBar(title: const Text('Acesso restrito')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock_outline, size: 48, color: Theme.of(context).colorScheme.outline),
                const SizedBox(height: 16),
                Text(
                  'Somente o dono MasterPalm pode editar o site público.',
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.go('/admin/dashboard'),
                  child: const Text('Voltar ao painel'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final async = ref.watch(marketingSiteConfigRawStreamProvider);
    ref.listen<AsyncValue<MarketingSiteConfig>>(marketingSiteConfigRawStreamProvider, (prev, next) {
      next.whenData((raw) {
        if (!_filled && mounted) {
          _apply(raw);
          setState(() => _filled = true);
        }
      });
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Site público (landing)'),
        actions: [
          if (_saving) const Center(child: Padding(padding: EdgeInsets.only(right: 16), child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)))),
        ],
      ),
      drawer: AdminDrawer(usuario: usuario),
      body: async.when(
        data: (_) => _form(context),
        loading: () => const LoadingView(message: 'Carregando configurações…'),
        error: (e, _) => UserFacingAsyncError(
          error: e,
          title: 'Não foi possível carregar',
          onRetry: () => ref.invalidate(marketingSiteConfigRawStreamProvider),
        ),
      ),
    );
  }

  Widget _form(BuildContext context) {
    final hint = Theme.of(context).colorScheme.onSurfaceVariant;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Estes dados alimentam a página inicial do app na web (landing). Campos vazios usam o texto padrão do sistema.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: hint),
        ),
        const SizedBox(height: 20),
        Text('Imagem de capa (hero)', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(
          'Cole uma URL HTTPS pública (ex.: Firebase Storage, CDN). Deixe em branco para não exibir foto.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: hint),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _heroImage,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'URL da imagem de capa',
            hintText: 'https://…',
          ),
          keyboardType: TextInputType.url,
          maxLines: 2,
        ),
        const SizedBox(height: 24),
        Text('Textos do hero', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        TextField(
          controller: _badge,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: 'Selo / linha curta acima do título',
            hintText: 'Padrão: Canal corporativo · denúncias internas · …',
            hintStyle: TextStyle(color: hint),
          ),
          maxLines: 2,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _title,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: 'Título principal',
            hintStyle: TextStyle(color: hint),
          ),
          maxLines: 3,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _subtitle,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'Subtítulo',
          ),
          maxLines: 4,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _tagline,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'Frase curta abaixo dos botões',
          ),
          maxLines: 2,
        ),
        const SizedBox(height: 24),
        Text('Contato e CTAs', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        TextField(
          controller: _whatsapp,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: 'WhatsApp para demonstração (número)',
            hintText: '5511999990000 (DDI + DDD + número, só dígitos)',
            hintStyle: TextStyle(color: hint, fontSize: 12),
          ),
          keyboardType: TextInputType.phone,
          maxLines: 1,
        ),
        const SizedBox(height: 6),
        Text(
          'Usado nos botões "Solicitar demonstração", WhatsApp na área de contato e links equivalentes. '
          'Deixe em branco para usar o número padrão do sistema.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: hint),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _email,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'E-mail de contato',
            hintText: MarketingUrls.emailContatoPadrao,
          ),
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _emailSubject,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'Assunto padrão do e-mail (mailto)',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _androidDownload,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: 'Download do app Android (Play Store ou APK)',
            hintText: 'https://play.google.com/… ou URL HTTPS do .apk',
            hintStyle: TextStyle(color: hint, fontSize: 12),
          ),
          keyboardType: TextInputType.url,
          maxLines: 2,
        ),
        const SizedBox(height: 6),
        Text(
          'O botão "App Android" na landing aparece só ao lado de "Solicitar demonstração" e "Acessar sistema" (topo e bloco final). '
          'Padrão: APK no Hosting (/downloads/MasterPalmCipa.apk). Pode sobrescrever (Play Store ou URL HTTPS do .apk). Em branco = padrão.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: hint),
        ),
        const SizedBox(height: 24),
        Text('Links', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        TextField(
          controller: _termos,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: 'URL dos termos de uso',
            hintText: 'https://cipa.mastepalm.com.br/termos',
            hintStyle: TextStyle(color: hint, fontSize: 12),
          ),
          keyboardType: TextInputType.url,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _siteMp,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: 'Site institucional MasterPalm',
            hintText: MarketingUrls.siteMasterpalm,
            hintStyle: TextStyle(color: hint, fontSize: 12),
          ),
          keyboardType: TextInputType.url,
        ),
        const SizedBox(height: 28),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.save_outlined),
          label: const Text('Salvar alterações'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => context.go('/'),
          child: const Text('Abrir landing (nova aba / início)'),
        ),
        const SizedBox(height: 32),
      ],
    );
  }
}

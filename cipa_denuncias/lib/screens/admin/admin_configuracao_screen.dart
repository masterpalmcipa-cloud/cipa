import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/psico_ia_assistente.dart';
import '../../core/errors/app_exception.dart';
import '../../core/saas/saas_access_policy.dart';
import '../../core/utils/browser_file_download.dart';
import '../../core/utils/launch_external_uri.dart';
import '../../models/empresa.dart';
import '../../models/plano_contrato_admin.dart';
import '../../models/unidade_empresa.dart';
import '../../providers/providers.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/loading_view.dart';

/// Base pública usada no QR (sem barra final).
String _defaultPublicBaseUrl() {
  if (kIsWeb) {
    final u = Uri.base;
    if (u.hasScheme && (u.scheme == 'http' || u.scheme == 'https')) {
      return u.origin;
    }
  }
  return '';
}

/// Link completo do canal público (para QR e cópia).
String effectiveCanalUrl(String baseField, String slug) {
  var b = baseField.trim().replaceAll(RegExp(r'/+$'), '');
  if (b.isEmpty) b = _defaultPublicBaseUrl();
  if (b.isEmpty) return '/d/$slug';
  return '$b/d/$slug';
}

/// Slug único por empresa (URL `?u=slug` e identificação interna).
String slugFilialNormalizado(String nomeOuRascunho) {
  var s = nomeOuRascunho.trim().toLowerCase();
  const from = 'áàãâéêíóôõúüçñ';
  const to = 'aaaaeeiooouucn';
  for (var i = 0; i < from.length; i++) {
    s = s.replaceAll(from[i], to[i]);
  }
  s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  s = s.replaceAll(RegExp(r'-+'), '-');
  s = s.replaceAll(RegExp(r'^-+|-+$'), '');
  return s;
}

/// QR em PNG grande (2048 px), correção de erro alta — adequado a impressão / cartaz.
Future<void> _baixarQrParaImpressao(
  BuildContext context, {
  required String canalUrl,
  required String slug,
}) async {
  if (!canalUrl.startsWith('http://') && !canalUrl.startsWith('https://')) {
    return;
  }
  if (!browserDownloadSupported) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'O download em alta qualidade para impressão está disponível ao usar o painel no navegador (Chrome, Edge ou Firefox).',
          ),
        ),
      );
    }
    return;
  }

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );

  try {
    final painter = QrPainter(
      data: canalUrl,
      version: QrVersions.auto,
      gapless: true,
      errorCorrectionLevel: QrErrorCorrectLevel.H,
    );
    const exportSize = 2048.0;
    final byteData = await painter.toImageData(exportSize);
    if (byteData == null) {
      throw StateError('byteData nulo');
    }
    final bytes = byteData.buffer.asUint8List(byteData.offsetInBytes, byteData.lengthInBytes);
    final safeSlug = slug.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final filename = 'masterpalm-cipa-qr-canal-$safeSlug.png';

    await triggerBrowserDownload(bytes, filename);

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Pronto! O arquivo “$filename” foi baixado em alta resolução — ideal para cartaz ou impressão nítida.',
          ),
        ),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível gerar o QR: $e')),
      );
    }
  } finally {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }
  }
}

class AdminConfiguracaoScreen extends ConsumerStatefulWidget {
  const AdminConfiguracaoScreen({super.key});

  @override
  ConsumerState<AdminConfiguracaoScreen> createState() => _AdminConfiguracaoScreenState();
}

class _AdminConfiguracaoScreenState extends ConsumerState<AdminConfiguracaoScreen> {
  late final TextEditingController _baseUrlCtrl;
  String? _mpFilialQueryHandled;

  @override
  void initState() {
    super.initState();
    _baseUrlCtrl = TextEditingController(text: _defaultPublicBaseUrl());
  }

  @override
  void dispose() {
    _baseUrlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;

    final mpFilial = GoRouterState.of(context).uri.queryParameters['mp_filial'];
    if (mpFilial != null && mpFilial != _mpFilialQueryHandled) {
      _mpFilialQueryHandled = mpFilial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final msg = switch (mpFilial) {
          'ok' =>
            'Pagamento registrado. A filial será ativada automaticamente após a confirmação do Mercado Pago (pode levar alguns instantes).',
          'pending' => 'Pagamento pendente. Quando for aprovado, a filial será ativada sozinha.',
          'fail' => 'Pagamento não concluído. Você pode tentar de novo em Continuar pagamento na filial pendente.',
          _ => null,
        };
        if (msg != null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        }
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Configuração'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/dashboard'),
        ),
      ),
      drawer: AdminDrawer(usuario: usuario),
      body: usuario == null || !usuario.ativo
          ? const Center(child: Text('Sessão inválida.'))
          : FutureBuilder<List<Empresa>>(
              future: ref.read(empresaRepositoryProvider).listForAdmin(usuario.empresaId),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const LoadingView(message: 'Carregando empresas…');
                }
                if (snap.hasError) {
                  return Center(child: Text('Erro: ${snap.error}'));
                }
                final empresas = snap.data ?? [];
                if (empresas.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.business_outlined, size: 48),
                          const SizedBox(height: 16),
                          Text(
                            'Nenhuma empresa vinculada ao seu usuário.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () => context.go('/admin/empresas/nova'),
                            child: const Text('Cadastrar empresa'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      'URL pública do canal',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      kIsWeb
                          ? 'O QR deve abrir o formulário de denúncia. Use sempre um endereço completo que termine em /d/SEU-SLUG (ex.: …/d/homologacao). Só a raiz do site (sem /d/…) abre a tela inicial, não o canal.'
                          : 'Informe a URL base onde o app está publicado (ex.: https://seudominio.com). O link final será …/d/slug.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _baseUrlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Base da URL (sem / no final)',
                        hintText: 'https://exemplo.com ou http://localhost:8080',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.link),
                      ),
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Filiais para denúncia',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Cadastre cada filial ou loja. No formulário público o denunciante poderá escolher a filial. '
                      'Opcionalmente, use no link ?u=slug-da-filial para pré-selecionar (o slug está na lista abaixo).',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 16),
                    ...empresas.map((e) => _FiliaisDenunciaCard(empresa: e)),
                    const SizedBox(height: 24),
                    ...empresas.map((e) {
                      final url = effectiveCanalUrl(_baseUrlCtrl.text, e.slug);
                      final qrUsavel = url.startsWith('http://') || url.startsWith('https://');
                      return _EmpresaQrCard(
                        empresa: e,
                        canalUrl: url,
                        onCopy: () async {
                          await Clipboard.setData(ClipboardData(text: url));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Copiado: $url')),
                            );
                          }
                        },
                        onDownloadPrint: qrUsavel
                            ? () => _baixarQrParaImpressao(
                                  context,
                                  canalUrl: url,
                                  slug: e.slug,
                                )
                            : null,
                      );
                    }),
                    const SizedBox(height: 24),
                    Text(
                      'WhatsApp Cloud API (Meta)',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Cada empresa cadastra o próprio token e Phone number ID do app na Meta: o uso e a cobrança ficam na conta WhatsApp Business de vocês, não na plataforma. '
                      'Se não preencher, o sistema pode usar os segredos WHATSAPP_* configurados no servidor (legado).',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 16),
                    ...empresas.map(
                      (e) => Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: _WhatsappCloudApiCard(empresa: e),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Notificações WhatsApp',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Defina números em formato internacional (ex.: 5511999990000). '
                      'Denúncias: até ${Empresa.maxNumerosDenuncias} números; se vazios, usa o WhatsApp corporativo da empresa. '
                      'Apoio psicológico: até ${Empresa.maxNumerosPsico} números só para nova sessão de atendimento.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 16),
                    ...empresas.map(
                      (e) => Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: _NotificacoesWhatsappCard(empresa: e),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Notificações por e-mail',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Até ${Empresa.maxEmailsNotificacaoDenuncias} e-mails para alertas de denúncia (prévia + link do painel) e até '
                      '${Empresa.maxEmailsNotificacaoPsico} para apoio psicológico (nova sessão e novas mensagens no chat humano). '
                      'É necessário configurar SMTP nas Cloud Functions (segredos EMAIL_SMTP_URL, EMAIL_FROM e PUBLIC_APP_BASE_URL).',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 16),
                    ...empresas.map(
                      (e) => Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: _NotificacoesEmailCard(empresa: e),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Chat de apoio psicológico',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Prazo indicativo para resposta humana, texto automático de boas-vindas e assistente de IA (Gemini) opcional — requer segredo GEMINI_API_KEY nas Functions.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 16),
                    ...empresas.map(
                      (e) => Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: _ApoioPsicoChatCard(empresa: e),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

class _ApoioPsicoChatCard extends ConsumerStatefulWidget {
  const _ApoioPsicoChatCard({required this.empresa});

  final Empresa empresa;

  @override
  ConsumerState<_ApoioPsicoChatCard> createState() => _ApoioPsicoChatCardState();
}

class _ApoioPsicoChatCardState extends ConsumerState<_ApoioPsicoChatCard> {
  late final TextEditingController _horasCtrl;
  late final TextEditingController _textoBoasVindasCtrl;
  late final TextEditingController _iaPromptCtrl;
  late final TextEditingController _iaModeloCtrl;
  late final TextEditingController _iaTempCtrl;
  bool _iaHabilitado = false;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    final h = widget.empresa.psicoPrazoRespostaHoras;
    _horasCtrl = TextEditingController(text: h != null && h > 0 ? '$h' : '');
    _textoBoasVindasCtrl = TextEditingController(text: widget.empresa.psicoTextoBoasVindas ?? '');
    _iaHabilitado = widget.empresa.psicoIaHabilitado;
    _iaPromptCtrl = TextEditingController(text: widget.empresa.psicoIaPromptSistema ?? '');
    _iaModeloCtrl = TextEditingController(
      text: PsicoIaAssistente.textoModeloParaCampo(widget.empresa.psicoIaModelo),
    );
    _iaTempCtrl = TextEditingController(
      text: PsicoIaAssistente.textoTemperaturaParaCampo(widget.empresa.psicoIaTemperatura),
    );
  }

  @override
  void dispose() {
    _horasCtrl.dispose();
    _textoBoasVindasCtrl.dispose();
    _iaPromptCtrl.dispose();
    _iaModeloCtrl.dispose();
    _iaTempCtrl.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final usuario = ref.read(currentUsuarioAdminProvider).valueOrNull;
    if (usuario == null || !usuario.ativo || !usuario.podeGerenciarEmpresa(widget.empresa.id)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sem permissão para alterar esta empresa.')),
      );
      return;
    }
    final horasRaw = _horasCtrl.text.trim();
    int? horas;
    if (horasRaw.isNotEmpty) {
      horas = int.tryParse(horasRaw);
      if (horas == null || horas < 1 || horas > 168) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Informe um prazo em horas entre 1 e 168, ou deixe em branco para usar o padrão (48).')),
        );
        return;
      }
    }

    final tempRaw = _iaTempCtrl.text.trim().replaceAll(',', '.');
    double? temperatura;
    if (tempRaw.isNotEmpty) {
      temperatura = double.tryParse(tempRaw);
      if (temperatura == null || temperatura < 0 || temperatura > 2) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Temperatura da IA: use um número entre 0 e 2 (ex.: 0,78) ou deixe em branco para o padrão.')),
        );
        return;
      }
    }

    setState(() => _salvando = true);
    try {
      final texto = _textoBoasVindasCtrl.text.trim();
      final promptIa = _iaPromptCtrl.text.trim();
      var modeloIa = _iaModeloCtrl.text.trim();
      if (modeloIa.isEmpty) modeloIa = PsicoIaAssistente.modeloGeminiPadrao;
      final temperaturaFinal = tempRaw.isEmpty ? PsicoIaAssistente.temperaturaPadrao : temperatura!;
      final atualizada = widget.empresa.copyWith(
        psicoPrazoRespostaHoras: horas,
        psicoTextoBoasVindas: texto.isEmpty ? null : texto,
        psicoIaHabilitado: _iaHabilitado,
        psicoIaPromptSistema: promptIa.isEmpty ? null : promptIa,
        psicoIaModelo: modeloIa,
        psicoIaTemperatura: temperaturaFinal,
      );
      await ref.read(empresaRepositoryProvider).update(atualizada);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Configurações do apoio psicológico salvas.')),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.empresa.nome,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _horasCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Prazo indicativo de resposta (horas úteis)',
                hintText: 'Ex.: 48 — vazio usa 48 no texto automático',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _textoBoasVindasCtrl,
              minLines: 3,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Texto automático de boas-vindas (opcional)',
                hintText: 'Se vazio, o sistema gera mensagem com o prazo acima.',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Habilitar aba “Apoio com IA” no chat público'),
              subtitle: const Text(
                'Por padrão fica ligado. Para respostas no chat, defina o segredo GEMINI_API_KEY no Firebase (Google AI Studio → API key) e faça deploy da função psicoIaResponder.',
              ),
              value: _iaHabilitado,
              onChanged: _salvando ? null : (v) => setState(() => _iaHabilitado = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _iaModeloCtrl,
              decoration: const InputDecoration(
                labelText: 'Modelo Gemini (opcional)',
                hintText: 'Padrão no servidor: gemini-2.5-flash',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              autocorrect: false,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _iaTempCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Temperatura (opcional)',
                hintText: '0 a 2 — vazio = 0,78 (padrão: tom mais natural)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _iaPromptCtrl,
              minLines: 5,
              maxLines: 16,
              decoration: InputDecoration(
                labelText: 'Instruções do sistema para a IA (opcional)',
                hintText: PsicoIaAssistente.dicaPromptOpcionalAdmin,
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _salvando ? null : _salvar,
              icon: _salvando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Salvar apoio psicológico'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmpresaQrCard extends StatelessWidget {
  const _EmpresaQrCard({
    required this.empresa,
    required this.canalUrl,
    required this.onCopy,
    this.onDownloadPrint,
  });

  final Empresa empresa;
  final String canalUrl;
  final VoidCallback onCopy;
  final VoidCallback? onDownloadPrint;

  @override
  Widget build(BuildContext context) {
    final qrUsavel = canalUrl.startsWith('http://') || canalUrl.startsWith('https://');

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(empresa.nome, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('Slug: ${empresa.slug}', style: Theme.of(context).textTheme.bodySmall),
            if (!qrUsavel) ...[
              const SizedBox(height: 8),
              Text(
                'Informe a URL base acima para gerar um QR que abra no celular (endereço absoluto http/https).',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
              ),
            ],
            const SizedBox(height: 16),
            Center(
              child: QrImageView(
                data: canalUrl,
                version: QrVersions.auto,
                size: 200,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              canalUrl,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onCopy,
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Copiar link do canal'),
            ),
            if (onDownloadPrint != null) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: onDownloadPrint,
                icon: const Icon(Icons.download_outlined),
                label: const Text('Baixar QR para impressão (alta qualidade)'),
              ),
              const SizedBox(height: 4),
              Text(
                'PNG 2048×2048 px — bom para cartaz e impressão nítida.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WhatsappCloudApiCard extends ConsumerStatefulWidget {
  const _WhatsappCloudApiCard({required this.empresa});

  final Empresa empresa;

  @override
  ConsumerState<_WhatsappCloudApiCard> createState() => _WhatsappCloudApiCardState();
}

class _WhatsappCloudApiCardState extends ConsumerState<_WhatsappCloudApiCard> {
  late final TextEditingController _token;
  late final TextEditingController _phoneNumberId;
  late final TextEditingController _apiVersion;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _token = TextEditingController();
    _phoneNumberId = TextEditingController();
    _apiVersion = TextEditingController(text: 'v21.0');
  }

  @override
  void dispose() {
    _token.dispose();
    _phoneNumberId.dispose();
    _apiVersion.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final usuario = ref.read(currentUsuarioAdminProvider).valueOrNull;
    if (usuario == null ||
        !usuario.ativo ||
        !usuario.podeAdministrarTenant ||
        !usuario.podeGerenciarEmpresa(widget.empresa.id)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sem permissão para alterar a integração WhatsApp desta empresa.')),
      );
      return;
    }
    final accessToken = _token.text.trim();
    final phoneNumberId = _phoneNumberId.text.trim();
    if (accessToken.isEmpty || phoneNumberId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Preencha o token de acesso e o Phone number ID.')),
      );
      return;
    }
    setState(() => _salvando = true);
    try {
      await ref.read(whatsappCloudApiServiceProvider).salvar(
            empresaId: widget.empresa.id,
            accessToken: accessToken,
            phoneNumberId: phoneNumberId,
            apiVersion: _apiVersion.text,
          );
      if (!mounted) return;
      _token.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Integração WhatsApp Cloud API salva. As mensagens passam a usar as credenciais da empresa.')),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _remover() async {
    final usuario = ref.read(currentUsuarioAdminProvider).valueOrNull;
    if (usuario == null ||
        !usuario.ativo ||
        !usuario.podeAdministrarTenant ||
        !usuario.podeGerenciarEmpresa(widget.empresa.id)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sem permissão para remover a integração.')),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remover integração WhatsApp Cloud API?'),
        content: const Text(
          'As notificações automáticas deixarão de usar o token desta empresa. '
          'Se existir configuração global no servidor (WHATSAPP_*), ela poderá ser usada como fallback.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remover')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _salvando = true);
    try {
      await ref.read(whatsappCloudApiServiceProvider).remover(empresaId: widget.empresa.id);
      if (!mounted) return;
      _token.clear();
      _phoneNumberId.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Integração removida.')),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;
    final empresaLive = ref.watch(empresaAdminStreamProvider).valueOrNull;
    final emp =
        (empresaLive != null && empresaLive.id == widget.empresa.id) ? empresaLive : widget.empresa;
    final podeEditar = usuario != null &&
        usuario.ativo &&
        usuario.podeAdministrarTenant &&
        usuario.podeGerenciarEmpresa(widget.empresa.id);
    final df = DateFormat('dd/MM/yyyy HH:mm');
    final atualizado = emp.whatsappCloudApiAtualizadoEm != null
        ? df.format(emp.whatsappCloudApiAtualizadoEm!.toLocal())
        : '—';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.cloud_outlined, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    emp.nome,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Chip(
                  label: Text(
                    emp.whatsappCloudApiConfigurado ? 'Credenciais salvas' : 'Não configurado',
                    style: const TextStyle(fontSize: 12),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Última atualização (servidor): $atualizado',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _token,
              enabled: podeEditar && !_salvando,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Access token (permanente ou de sistema)',
                hintText: 'Cole um token novo — o anterior não é exibido por segurança',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              autocorrect: false,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneNumberId,
              enabled: podeEditar && !_salvando,
              decoration: const InputDecoration(
                labelText: 'Phone number ID',
                hintText: 'ID do número na Meta',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              keyboardType: TextInputType.text,
              autocorrect: false,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _apiVersion,
              enabled: podeEditar && !_salvando,
              decoration: const InputDecoration(
                labelText: 'Versão da API Graph (opcional)',
                hintText: 'v21.0',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              autocorrect: false,
            ),
            if (!podeEditar) ...[
              const SizedBox(height: 12),
              Text(
                'Apenas administradores da empresa (ou dono do app) podem alterar esta integração.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: (!podeEditar || _salvando) ? null : _salvar,
                  icon: _salvando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: const Text('Salvar credenciais'),
                ),
                OutlinedButton.icon(
                  onPressed: (!podeEditar || _salvando || !emp.whatsappCloudApiConfigurado) ? null : _remover,
                  icon: const Icon(Icons.link_off_outlined),
                  label: const Text('Remover integração'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificacoesWhatsappCard extends ConsumerStatefulWidget {
  const _NotificacoesWhatsappCard({required this.empresa});

  final Empresa empresa;

  @override
  ConsumerState<_NotificacoesWhatsappCard> createState() => _NotificacoesWhatsappCardState();
}

class _NotificacoesWhatsappCardState extends ConsumerState<_NotificacoesWhatsappCard> {
  late final List<TextEditingController> _den;
  late final List<TextEditingController> _psico;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _den = List.generate(
      Empresa.maxNumerosDenuncias,
      (i) => TextEditingController(
        text: i < widget.empresa.whatsappNotificacaoDenuncias.length
            ? widget.empresa.whatsappNotificacaoDenuncias[i]
            : '',
      ),
    );
    _psico = List.generate(
      Empresa.maxNumerosPsico,
      (i) => TextEditingController(
        text: i < widget.empresa.whatsappNotificacaoPsico.length ? widget.empresa.whatsappNotificacaoPsico[i] : '',
      ),
    );
  }

  @override
  void dispose() {
    for (final c in _den) {
      c.dispose();
    }
    for (final c in _psico) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> _coletar(List<TextEditingController> ctrls, int max) {
    return ctrls.map((c) => c.text.trim()).where((s) => s.isNotEmpty).take(max).toList();
  }

  Future<void> _salvar() async {
    final usuario = ref.read(currentUsuarioAdminProvider).valueOrNull;
    if (usuario == null || !usuario.ativo || !usuario.podeGerenciarEmpresa(widget.empresa.id)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sem permissão para alterar esta empresa.')),
      );
      return;
    }
    setState(() => _salvando = true);
    try {
      final den = _coletar(_den, Empresa.maxNumerosDenuncias);
      final ps = _coletar(_psico, Empresa.maxNumerosPsico);
      final atualizada = widget.empresa.copyWith(
        whatsappNotificacaoDenuncias: den,
        whatsappNotificacaoPsico: ps,
      );
      await ref.read(empresaRepositoryProvider).update(atualizada);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Números de notificação salvos.')),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.psychology_outlined, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.empresa.nome,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'WhatsApp corporativo (cadastro da empresa): ${widget.empresa.whatsapp.isEmpty ? "—" : widget.empresa.whatsapp} — usado como fallback só para denúncias.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            Text('Apoio psicológico (só atendimento)', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            for (var i = 0; i < _psico.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: _psico[i],
                  decoration: InputDecoration(
                    labelText: 'Psicólogo(a) ${i + 1}',
                    hintText: '5511999990000',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  keyboardType: TextInputType.phone,
                ),
              ),
            const SizedBox(height: 8),
            Text('Denúncias (alerta operacional)', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            for (var i = 0; i < _den.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: _den[i],
                  decoration: InputDecoration(
                    labelText: 'Destino ${i + 1}',
                    hintText: '5511999990000',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  keyboardType: TextInputType.phone,
                ),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _salvando ? null : _salvar,
              icon: _salvando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Salvar números'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificacoesEmailCard extends ConsumerStatefulWidget {
  const _NotificacoesEmailCard({required this.empresa});

  final Empresa empresa;

  @override
  ConsumerState<_NotificacoesEmailCard> createState() => _NotificacoesEmailCardState();
}

class _NotificacoesEmailCardState extends ConsumerState<_NotificacoesEmailCard> {
  late final List<TextEditingController> _den;
  late final List<TextEditingController> _psico;
  late final TextEditingController _publicBaseUrl;
  bool _salvando = false;

  static final _emailOk = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void initState() {
    super.initState();
    _den = List.generate(
      Empresa.maxEmailsNotificacaoDenuncias,
      (i) => TextEditingController(
        text: i < widget.empresa.emailsNotificacaoDenuncias.length
            ? widget.empresa.emailsNotificacaoDenuncias[i]
            : '',
      ),
    );
    _psico = List.generate(
      Empresa.maxEmailsNotificacaoPsico,
      (i) => TextEditingController(
        text: i < widget.empresa.emailsNotificacaoPsico.length ? widget.empresa.emailsNotificacaoPsico[i] : '',
      ),
    );
    _publicBaseUrl = TextEditingController(text: widget.empresa.publicBaseUrlForEmails ?? '');
  }

  @override
  void dispose() {
    for (final c in _den) {
      c.dispose();
    }
    for (final c in _psico) {
      c.dispose();
    }
    _publicBaseUrl.dispose();
    super.dispose();
  }

  List<String> _coletarEmails(List<TextEditingController> ctrls, int max) {
    return ctrls.map((c) => c.text.trim().toLowerCase()).where((s) => s.isNotEmpty).take(max).toList();
  }

  Future<void> _salvar() async {
    final usuario = ref.read(currentUsuarioAdminProvider).valueOrNull;
    if (usuario == null || !usuario.ativo || !usuario.podeGerenciarEmpresa(widget.empresa.id)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sem permissão para alterar esta empresa.')),
      );
      return;
    }
    for (final c in [..._den, ..._psico]) {
      final t = c.text.trim();
      if (t.isNotEmpty && !_emailOk.hasMatch(t)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('E-mail inválido: $t')),
        );
        return;
      }
    }
    final pub = _publicBaseUrl.text.trim();
    if (pub.isNotEmpty &&
        !(pub.startsWith('http://') || pub.startsWith('https://')) &&
        !pub.startsWith('//')) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('URL base deve começar com https:// (ou http:// em dev).')),
      );
      return;
    }
    setState(() => _salvando = true);
    try {
      final den = _coletarEmails(_den, Empresa.maxEmailsNotificacaoDenuncias);
      final ps = _coletarEmails(_psico, Empresa.maxEmailsNotificacaoPsico);
      final atualizada = widget.empresa.copyWith(
        emailsNotificacaoDenuncias: den,
        emailsNotificacaoPsico: ps,
        publicBaseUrlForEmails: pub.isEmpty ? null : pub.replaceAll(RegExp(r'/+$'), ''),
      );
      await ref.read(empresaRepositoryProvider).update(atualizada);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('E-mails de notificação salvos.')),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.mark_email_unread_outlined, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.empresa.nome,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _publicBaseUrl,
              decoration: const InputDecoration(
                labelText: 'URL base para links nos e-mails (opcional)',
                hintText: 'https://seu-dominio.com — se vazio, usa o segredo PUBLIC_APP_BASE_URL',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              keyboardType: TextInputType.url,
              autocorrect: false,
            ),
            const SizedBox(height: 16),
            Text('Denúncias (prévia + link)', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            for (var i = 0; i < _den.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: _den[i],
                  decoration: InputDecoration(
                    labelText: 'E-mail autorizado ${i + 1}',
                    hintText: 'nome@empresa.com',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                ),
              ),
            const SizedBox(height: 8),
            Text('Apoio psicológico (sessão e chat humano)', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            for (var i = 0; i < _psico.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: _psico[i],
                  decoration: InputDecoration(
                    labelText: 'Psicólogo(a) — e-mail ${i + 1}',
                    hintText: 'psico@empresa.com',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                ),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _salvando ? null : _salvar,
              icon: _salvando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Salvar e-mails'),
            ),
          ],
        ),
      ),
    );
  }
}

int _proximaOrdemFilial(List<UnidadeEmpresa> list) {
  if (list.isEmpty) return 0;
  return list.map((e) => e.ordem).reduce((a, b) => a > b ? a : b) + 1;
}

String _textoStatusFilial(UnidadeEmpresa u) {
  switch (u.statusFilialEfetivo) {
    case UnidadeStatusFilial.pendentePagamento:
      return 'Pendente de ativação';
    case UnidadeStatusFilial.cancelada:
      return 'Cancelada';
    case UnidadeStatusFilial.inativa:
      return 'Inativa';
    case UnidadeStatusFilial.ativa:
    default:
      return 'Ativa';
  }
}

String _textoTipoAtivacao(UnidadeEmpresa u) {
  switch (u.activationTypeEfetivo) {
    case UnidadeActivationType.paidExtra:
      return 'Extra (taxa única)';
    case UnidadeActivationType.paidExtraPending:
      return 'Extra — pagamento pendente';
    case UnidadeActivationType.included:
    default:
      return 'Inclusa no plano';
  }
}

Future<void> _abrirCheckoutFilialExtra(BuildContext context, WidgetRef ref, String unidadeId) async {
  try {
    var base = '';
    if (kIsWeb) {
      final u = Uri.base;
      if (u.hasScheme && (u.scheme == 'http' || u.scheme == 'https')) {
        base = u.origin;
      }
    }
    final url = await ref.read(saasBillingServiceProvider).criarCheckout(
          tipo: 'filial_extra',
          appBaseUrl: base.isEmpty ? null : base,
          unidadeId: unidadeId,
        );
    final uri = Uri.parse(url);
    final ok = await launchExternalUri(uri);
    if (!ok) {
      throw AppException('Não foi possível abrir o checkout.');
    }
  } on AppException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    }
  }
}

Future<void> _mostrarDialogPosPrecadastroPendente(
  BuildContext parentContext,
  WidgetRef ref, {
  required String unidadeId,
}) async {
  await showDialog<void>(
    context: parentContext,
    builder: (ctx) => AlertDialog(
      title: const Text('Ativação da filial'),
      content: const Text(
        'Para concluir a ativação desta filial, é necessário pagar a taxa única de ativação no valor de R\$ 49,90 '
        '(Mercado Pago). Enquanto isso, ela permanece como pré-cadastro e não aparece no canal público.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar por agora'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.pop(ctx);
            _abrirCheckoutFilialExtra(parentContext, ref, unidadeId);
          },
          child: const Text('Ir para pagamento'),
        ),
      ],
    ),
  );
}

Future<void> _abrirDialogFilial(
  BuildContext context, {
  required Empresa empresa,
  required List<UnidadeEmpresa> unidadesParaCota,
  UnidadeEmpresa? existing,
  int proximaOrdemSugestao = 0,
}) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => _FilialEditorDialog(
      parentContext: context,
      empresa: empresa,
      existing: existing,
      proximaOrdemSugestao: proximaOrdemSugestao,
      unidadesParaCota: unidadesParaCota,
    ),
  );
}

Future<void> _confirmarExcluirFilial(
  BuildContext context,
  WidgetRef ref,
  Empresa empresa,
  UnidadeEmpresa u,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Excluir filial?'),
      content: Text('Remover "${u.nome}"? Denúncias já registradas mantêm o nome da filial no histórico.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Excluir')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    await ref.read(unidadeEmpresaRepositoryProvider).delete(empresa.id, u.id);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Filial "${u.nome}" removida.')),
      );
    }
  } on FirebaseException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? e.code)),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    }
  }
}

class _FilialEditorDialog extends ConsumerStatefulWidget {
  const _FilialEditorDialog({
    required this.parentContext,
    required this.empresa,
    required this.unidadesParaCota,
    this.existing,
    this.proximaOrdemSugestao = 0,
  });

  final BuildContext parentContext;
  final Empresa empresa;
  final List<UnidadeEmpresa> unidadesParaCota;
  final UnidadeEmpresa? existing;
  final int proximaOrdemSugestao;

  @override
  ConsumerState<_FilialEditorDialog> createState() => _FilialEditorDialogState();
}

class _FilialEditorDialogState extends ConsumerState<_FilialEditorDialog> {
  late final TextEditingController _nome;
  late final TextEditingController _slug;
  late final TextEditingController _ordem;
  late final TextEditingController _codigo;
  late final TextEditingController _cidade;
  late final TextEditingController _estado;
  late final TextEditingController _endereco;
  late final TextEditingController _responsavel;
  late final TextEditingController _telefone;
  late final TextEditingController _email;
  late final TextEditingController _obs;
  late bool _ativo;
  bool _salvando = false;

  bool get _editandoPendente =>
      widget.existing != null && widget.existing!.estaPendentePagamento;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nome = TextEditingController(text: e?.nome ?? '');
    _slug = TextEditingController(text: e?.slug ?? '');
    _ordem = TextEditingController(
      text: e != null ? '${e.ordem}' : '${widget.proximaOrdemSugestao}',
    );
    _codigo = TextEditingController(text: e?.codigoInterno ?? '');
    _cidade = TextEditingController(text: e?.cidade ?? '');
    _estado = TextEditingController(text: e?.estado ?? '');
    _endereco = TextEditingController(text: e?.endereco ?? '');
    _responsavel = TextEditingController(text: e?.responsavel ?? '');
    _telefone = TextEditingController(text: e?.telefone ?? '');
    _email = TextEditingController(text: e?.email ?? '');
    _obs = TextEditingController(text: e?.observacaoInterna ?? '');
    _ativo = e?.ativo ?? true;
  }

  @override
  void dispose() {
    _nome.dispose();
    _slug.dispose();
    _ordem.dispose();
    _codigo.dispose();
    _cidade.dispose();
    _estado.dispose();
    _endereco.dispose();
    _responsavel.dispose();
    _telefone.dispose();
    _email.dispose();
    _obs.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final nome = _nome.text.trim();
    if (nome.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe o nome da filial.')),
      );
      return;
    }
    var slug = slugFilialNormalizado(_slug.text);
    if (slug.isEmpty) slug = slugFilialNormalizado(nome);
    if (slug.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Slug inválido. Use letras, números e hífens (ex.: loja-centro).')),
      );
      return;
    }

    final ordem = int.tryParse(_ordem.text.trim()) ?? 0;
    final repo = ref.read(unidadeEmpresaRepositoryProvider);
    final disponivel = await repo.slugDisponivel(
      widget.empresa.id,
      slug,
      excludeUnidadeId: widget.existing?.id,
    );
    if (!disponivel) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Já existe uma filial com este slug.')),
        );
      }
      return;
    }

    final usuario = ref.read(currentUsuarioAdminProvider).valueOrNull;
    if (usuario == null || !usuario.ativo) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sessão inválida.')),
        );
      }
      return;
    }

    setState(() => _salvando = true);
    try {
      final ex = widget.existing;
      final empFresh = await ref.read(empresaRepositoryProvider).getById(widget.empresa.id) ?? widget.empresa;

      if (ex == null) {
        final maxFilial = SaasAccessPolicy.maxFiliaisAtivasPermitidas(
          empresa: empFresh,
          usuario: usuario,
        );
        if (maxFilial <= 0) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'O plano grátis inclui apenas a matriz (sem filiais adicionais). '
                  'Assine um plano Pro para cadastrar filiais.',
                ),
              ),
            );
          }
          return;
        }
        final precisa = SaasAccessPolicy.precisaPagarNovaFilial(
          empresa: empFresh,
          usuario: usuario,
          unidades: widget.unidadesParaCota,
          isNovaFilial: true,
        );
        final u = UnidadeEmpresa(
          id: '',
          empresaId: widget.empresa.id,
          nome: nome,
          slug: slug,
          ativo: precisa ? false : true,
          ordem: ordem,
          codigoInterno: _codigo.text.trim().isEmpty ? null : _codigo.text.trim(),
          cidade: _cidade.text.trim().isEmpty ? null : _cidade.text.trim(),
          estado: _estado.text.trim().isEmpty ? null : _estado.text.trim().toUpperCase(),
          endereco: _endereco.text.trim().isEmpty ? null : _endereco.text.trim(),
          responsavel: _responsavel.text.trim().isEmpty ? null : _responsavel.text.trim(),
          telefone: _telefone.text.trim().isEmpty ? null : _telefone.text.trim(),
          email: _email.text.trim().isEmpty ? null : _email.text.trim(),
          observacaoInterna: _obs.text.trim().isEmpty ? null : _obs.text.trim(),
          statusFilial: precisa ? UnidadeStatusFilial.pendentePagamento : UnidadeStatusFilial.ativa,
          activationType:
              precisa ? UnidadeActivationType.paidExtraPending : UnidadeActivationType.included,
          createdByUid: usuario.id,
        );
        final novoId = await repo.create(widget.empresa.id, u);
        final parentCtx = widget.parentContext;
        if (mounted) Navigator.of(context).pop();
        if (precisa) {
          if (parentCtx.mounted) {
            await _mostrarDialogPosPrecadastroPendente(parentCtx, ref, unidadeId: novoId);
          }
        } else if (parentCtx.mounted) {
          ScaffoldMessenger.of(parentCtx).showSnackBar(
            const SnackBar(content: Text('Filial criada e ativa no canal.')),
          );
        }
      } else {
        final ativoFinal = _editandoPendente ? false : _ativo;
        final u = ex.copyWith(
          nome: nome,
          slug: slug,
          ativo: ativoFinal,
          ordem: ordem,
          codigoInterno: _codigo.text.trim().isEmpty ? null : _codigo.text.trim(),
          cidade: _cidade.text.trim().isEmpty ? null : _cidade.text.trim(),
          estado: _estado.text.trim().isEmpty ? null : _estado.text.trim().toUpperCase(),
          endereco: _endereco.text.trim().isEmpty ? null : _endereco.text.trim(),
          responsavel: _responsavel.text.trim().isEmpty ? null : _responsavel.text.trim(),
          telefone: _telefone.text.trim().isEmpty ? null : _telefone.text.trim(),
          email: _email.text.trim().isEmpty ? null : _email.text.trim(),
          observacaoInterna: _obs.text.trim().isEmpty ? null : _obs.text.trim(),
        );
        await repo.update(widget.empresa.id, u);
        final pc = widget.parentContext;
        if (mounted) Navigator.of(context).pop();
        if (pc.mounted) {
          ScaffoldMessenger.of(pc).showSnackBar(
            const SnackBar(content: Text('Filial atualizada.')),
          );
        }
      }
    } on FirebaseException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message ?? e.code)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final titulo = widget.existing == null
        ? 'Nova filial'
        : _editandoPendente
            ? 'Editar pré-cadastro'
            : 'Editar filial';

    return AlertDialog(
      title: Text(titulo),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_editandoPendente)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Material(
                    color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(Icons.schedule_outlined, color: Theme.of(context).colorScheme.error),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Pendente de ativação — não aparece no formulário público até o pagamento da taxa única.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              TextField(
                controller: _nome,
                decoration: const InputDecoration(
                  labelText: 'Nome da filial',
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _codigo,
                decoration: const InputDecoration(
                  labelText: 'Código interno (opcional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _cidade,
                      decoration: const InputDecoration(
                        labelText: 'Cidade',
                        border: OutlineInputBorder(),
                      ),
                      textCapitalization: TextCapitalization.words,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _estado,
                      decoration: const InputDecoration(
                        labelText: 'UF',
                        border: OutlineInputBorder(),
                      ),
                      maxLength: 2,
                      textCapitalization: TextCapitalization.characters,
                      buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _endereco,
                decoration: const InputDecoration(
                  labelText: 'Endereço (opcional)',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _responsavel,
                decoration: const InputDecoration(
                  labelText: 'Responsável (opcional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _telefone,
                decoration: const InputDecoration(
                  labelText: 'Telefone (opcional)',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _email,
                decoration: const InputDecoration(
                  labelText: 'E-mail (opcional)',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _slug,
                decoration: const InputDecoration(
                  labelText: 'Slug / canal (opcional)',
                  hintText: 'ex.: loja-centro',
                  helperText: 'Se vazio, será gerado a partir do nome.',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ordem,
                decoration: const InputDecoration(
                  labelText: 'Ordem na lista',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _obs,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Observação interna (opcional)',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              if (!_editandoPendente && widget.existing != null) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  value: _ativo,
                  onChanged: _salvando ? null : (v) => setState(() => _ativo = v),
                  title: const Text('Ativa no canal de denúncia'),
                  contentPadding: EdgeInsets.zero,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _salvando ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _salvando ? null : _salvar,
          child: _salvando
              ? const SizedBox(
                  height: 22,
                  width: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Salvar'),
        ),
      ],
    );
  }
}

Future<void> _confirmarCancelarPrecadastro(
  BuildContext context,
  WidgetRef ref,
  Empresa empresa,
  UnidadeEmpresa u,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Cancelar pré-cadastro?'),
      content: Text(
        'A filial “${u.nome}” será marcada como cancelada e não poderá ser ativada por pagamento. '
        'Você poderá cadastrar outra depois, se precisar.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cancelar pré-cadastro')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    final atualizada = u.copyWith(
      ativo: false,
      statusFilial: UnidadeStatusFilial.cancelada,
      cobrancaSaasId: null,
    );
    await ref.read(unidadeEmpresaRepositoryProvider).update(empresa.id, atualizada);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pré-cadastro de “${u.nome}” cancelado.')),
      );
    }
  } on FirebaseException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? e.code)));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    }
  }
}

class _FiliaisDenunciaCard extends ConsumerWidget {
  const _FiliaisDenunciaCard({required this.empresa});

  final Empresa empresa;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;
    final empresaLive = ref.watch(empresaAdminStreamProvider).valueOrNull;
    final empLinha = (empresaLive != null && empresaLive.id == empresa.id) ? empresaLive : empresa;

    final podeEditar =
        usuario != null && usuario.podeAdministrarTenant && usuario.podeGerenciarEmpresa(empresa.id);
    final df = DateFormat('dd/MM/yyyy');

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.storefront_outlined, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    empresa.nome,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Filiais ativas aparecem no formulário de denúncia. Pré-cadastros pendentes de pagamento ficam só no painel até a ativação.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<UnidadeEmpresa>>(
              stream: ref.read(unidadeEmpresaRepositoryProvider).streamTodasOrdenadas(empresa.id),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(
                    'Erro ao carregar filiais: ${snapshot.error}',
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  );
                }
                final list = snapshot.data ?? [];
                final plano = PlanoContratoAdmin.fromFirestore(empLinha.saasBilling?.planoContrato) ??
                    PlanoContratoAdmin.free;
                final maxFiliais = usuario != null
                    ? SaasAccessPolicy.maxFiliaisAtivasPermitidas(empresa: empLinha, usuario: usuario)
                    : 0;
                final ocupandoCota = SaasAccessPolicy.countUnidadesOcupandoCota(list);
                final ativasCanal = list
                    .where(
                      (u) =>
                          u.ativo &&
                          !u.estaPendentePagamento &&
                          u.statusFilialEfetivo != UnidadeStatusFilial.cancelada,
                    )
                    .length;
                final extrasAtivadas = list
                    .where(
                      (u) =>
                          u.ativo &&
                          u.activationTypeEfetivo == UnidadeActivationType.paidExtra &&
                          u.statusFilialEfetivo != UnidadeStatusFilial.cancelada,
                    )
                    .length;
                final inclusasAtivas = ativasCanal - extrasAtivadas;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Resumo', style: Theme.of(context).textTheme.labelLarge),
                            const SizedBox(height: 6),
                            Text('Plano: ${plano.labelComercial}', style: Theme.of(context).textTheme.bodySmall),
                            Text(
                              maxFiliais >= 999
                                  ? 'Filiais ativas no canal: $ativasCanal (cota ampliada — suporte MasterPalm)'
                                  : maxFiliais <= 0
                                      ? 'Plano atual: apenas matriz — nenhuma filial adicional no canal.'
                                      : 'Filiais ativas no canal: $ativasCanal • Vagas em uso: $ocupandoCota / $maxFiliais',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (maxFiliais > 0 && maxFiliais < 999)
                              Text(
                                'Inclusas no plano (ativas): $inclusasAtivas • Extras ativadas (taxa única): $extrasAtivadas',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (list.isEmpty)
                      Text(
                        maxFiliais <= 0
                            ? 'Nenhuma filial cadastrada. No plano grátis o canal usa só a matriz; filiais exigem plano Pro.'
                            : 'Nenhuma filial cadastrada. A primeira filial costuma estar inclusa no plano; as seguintes podem gerar taxa única.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      )
                    else
                      ...list.map((u) {
                        final pendente = u.estaPendentePagamento;
                        final cancel = u.statusFilialEfetivo == UnidadeStatusFilial.cancelada;
                        final cidadeUf = [u.cidade?.trim(), u.estado?.trim()]
                            .where((s) => s != null && s.isNotEmpty)
                            .join(' / ');
                        final linhaLocal = cidadeUf.isEmpty ? '—' : cidadeUf;
                        final criado = u.createdAt != null ? df.format(u.createdAt!) : '—';

                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          elevation: 0,
                          color: pendente
                              ? Theme.of(context).colorScheme.secondaryContainer.withValues(alpha: 0.35)
                              : Theme.of(context).colorScheme.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: pendente
                                  ? Theme.of(context).colorScheme.secondary
                                  : Theme.of(context).colorScheme.outlineVariant,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            u.nome,
                                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '$linhaLocal • Slug: ${u.slug}',
                                            style: Theme.of(context).textTheme.bodySmall,
                                          ),
                                          Text(
                                            'Criada em: $criado',
                                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          alignment: WrapAlignment.end,
                                          children: [
                                            Chip(
                                              label: Text(
                                                _textoStatusFilial(u),
                                                style: const TextStyle(fontSize: 12),
                                              ),
                                              visualDensity: VisualDensity.compact,
                                              padding: EdgeInsets.zero,
                                            ),
                                            Chip(
                                              label: Text(
                                                _textoTipoAtivacao(u),
                                                style: const TextStyle(fontSize: 12),
                                              ),
                                              visualDensity: VisualDensity.compact,
                                              padding: EdgeInsets.zero,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                if (podeEditar) ...[
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      if (pendente) ...[
                                        OutlinedButton.icon(
                                          onPressed: () => _abrirDialogFilial(
                                            context,
                                            empresa: empLinha,
                                            unidadesParaCota: list,
                                            existing: u,
                                          ),
                                          icon: const Icon(Icons.edit_outlined, size: 18),
                                          label: const Text('Editar dados'),
                                        ),
                                        FilledButton.icon(
                                          onPressed: () => _abrirCheckoutFilialExtra(context, ref, u.id),
                                          icon: const Icon(Icons.payment_outlined, size: 18),
                                          label: const Text('Continuar pagamento'),
                                        ),
                                        TextButton.icon(
                                          onPressed: () =>
                                              _confirmarCancelarPrecadastro(context, ref, empresa, u),
                                          icon: Icon(Icons.cancel_outlined, size: 18, color: Theme.of(context).colorScheme.error),
                                          label: Text(
                                            'Cancelar pré-cadastro',
                                            style: TextStyle(color: Theme.of(context).colorScheme.error),
                                          ),
                                        ),
                                      ] else ...[
                                        IconButton(
                                          tooltip: 'Editar',
                                          icon: const Icon(Icons.edit_outlined),
                                          onPressed: () => _abrirDialogFilial(
                                            context,
                                            empresa: empLinha,
                                            unidadesParaCota: list,
                                            existing: u,
                                          ),
                                        ),
                                        if (!cancel)
                                          IconButton(
                                            tooltip: 'Excluir',
                                            icon: const Icon(Icons.delete_outline),
                                            onPressed: () =>
                                                _confirmarExcluirFilial(context, ref, empresa, u),
                                          ),
                                      ],
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      }),
                    if (podeEditar) ...[
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: maxFiliais <= 0
                            ? () {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Plano grátis: apenas matriz. Assine um plano Pro para adicionar filiais.',
                                    ),
                                  ),
                                );
                              }
                            : () async {
                                final u0 = ref.read(currentUsuarioAdminProvider).valueOrNull;
                                if (u0 == null || !context.mounted) return;
                                final empFresh =
                                    await ref.read(empresaRepositoryProvider).getById(empresa.id) ?? empresa;
                                if (!context.mounted) return;
                                await _abrirDialogFilial(
                                  context,
                                  empresa: empFresh,
                                  unidadesParaCota: list,
                                  proximaOrdemSugestao: _proximaOrdemFilial(list),
                                );
                              },
                        icon: const Icon(Icons.add_business_outlined),
                        label: const Text('Nova filial'),
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

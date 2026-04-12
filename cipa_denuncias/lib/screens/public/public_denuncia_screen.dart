import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utils/branding_theme.dart';
import '../../core/utils/launch_external_uri.dart';
import '../../core/utils/consentimento_snapshot.dart';
import '../../models/denuncia_sucesso_extra.dart';
import '../../models/empresa.dart';
import '../../models/enums.dart';
import '../../models/unidade_empresa.dart';
import '../../providers/providers.dart';
import '../../services/denuncia_submit_service.dart';
import '../../widgets/common/error_display.dart';
import '../../widgets/common/loading_view.dart';
import '../../widgets/common/web_safe_network_image.dart';

class PublicDenunciaScreen extends ConsumerStatefulWidget {
  const PublicDenunciaScreen({super.key, required this.slug, this.unidadeSlugQuery});

  final String slug;
  /// Unidade opcional via `?u=slug-da-unidade` (retrocompatível).
  final String? unidadeSlugQuery;

  @override
  ConsumerState<PublicDenunciaScreen> createState() => _PublicDenunciaScreenState();
}

class _PublicDenunciaScreenState extends ConsumerState<PublicDenunciaScreen> {
  final _formKey = GlobalKey<FormState>();
  TipoDenuncia _tipo = TipoDenuncia.anonima;
  CategoriaDenuncia _categoria = CategoriaDenuncia.seguranca;
  PrioridadeDenuncia _prioridade = PrioridadeDenuncia.media;
  final _localCtrl = TextEditingController();
  final _mensagemCtrl = TextEditingController();
  final _nomeCtrl = TextEditingController();
  final _telCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _emailContatoAnonCtrl = TextEditingController();
  bool _consent = false;
  UnidadeEmpresa? _unidadeSelecionada;
  bool _loading = false;
  /// Evita envio duplo antes do primeiro frame de loading.
  bool _envioEmAndamento = false;
  Uint8List? _imgBytes;
  String? _imgMime;
  String? _imgExt;

  @override
  void dispose() {
    _localCtrl.dispose();
    _mensagemCtrl.dispose();
    _nomeCtrl.dispose();
    _telCtrl.dispose();
    _emailCtrl.dispose();
    _emailContatoAnonCtrl.dispose();
    super.dispose();
  }

  TipoDenuncia _tipoEfetivo(Empresa empresa) {
    if (!empresa.permitirAnonima && empresa.permitirIdentificada) {
      return TipoDenuncia.identificada;
    }
    if (empresa.permitirAnonima && !empresa.permitirIdentificada) {
      return TipoDenuncia.anonima;
    }
    return _tipo;
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final x = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1920,
      imageQuality: 85,
    );
    if (x == null) return;
    final bytes = await x.readAsBytes();
    final mime = x.mimeType ?? 'image/jpeg';
    setState(() {
      _imgBytes = bytes;
      _imgMime = mime;
      _imgExt = mime.contains('/') ? mime.split('/').last : 'jpg';
    });
  }

  void _removerImagem() {
    setState(() {
      _imgBytes = null;
      _imgMime = null;
      _imgExt = null;
    });
  }

  Future<void> _submit(Empresa empresa) async {
    if (_envioEmAndamento) return;
    if (!_formKey.currentState!.validate()) return;
    if (!_consent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aceite o termo de ciência para continuar.')),
      );
      return;
    }

    final tipo = _tipoEfetivo(empresa);

    setState(() {
      _envioEmAndamento = true;
      _loading = true;
    });

    try {
      final service = ref.read(denunciaSubmitServiceProvider);
      final unidadeEfetivaEnvio = _unidadeSelecionada ??
          () {
            final list = ref.read(_unidadesEmpresaProvider(empresa.id)).valueOrNull ?? const <UnidadeEmpresa>[];
            if (list.length == 1) return list.first;
            if (widget.unidadeSlugQuery != null && widget.unidadeSlugQuery!.trim().isNotEmpty) {
              final q = widget.unidadeSlugQuery!.trim().toLowerCase();
              for (final u in list) {
                if (u.slug.toLowerCase() == q) return u;
              }
            }
            return null;
          }();
      final result = await service.enviar(
        empresa: empresa,
        payload: DenunciaSubmitPayload(
          tipo: tipo,
          categoria: _categoria,
          prioridade: _prioridade,
          local: _localCtrl.text,
          mensagem: _mensagemCtrl.text,
          nome: _nomeCtrl.text,
          telefone: _telCtrl.text,
          email: _emailCtrl.text.isEmpty ? null : _emailCtrl.text,
          emailContatoOpcional: tipo == TipoDenuncia.anonima ? _emailContatoAnonCtrl.text : null,
          imagemBytes: _imgBytes,
          imagemContentType: _imgMime,
          imagemExtensao: _imgExt,
          consentimento: _consent,
          consentimentoResumo: buildConsentimentoResumo(empresa),
          unidadeId: unidadeEfetivaEnvio?.id,
          unidadeNome: unidadeEfetivaEnvio?.nome,
        ),
      );
      if (!mounted) return;
      context.go(
        '/d/${widget.slug}/sucesso?p=${Uri.encodeComponent(result.protocolo)}',
        extra: DenunciaSucessoExtra(
          protocolo: result.protocolo,
          pinAcompanhamento: result.pinAcompanhamento,
        ),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao enviar: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _envioEmAndamento = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.slug.trim().isEmpty) {
      return Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        body: const _PublicMessagePage(
          icon: Icons.link_off_outlined,
          title: 'Link inválido',
          message:
              'O endereço do canal está incompleto. Use o QR Code ou o link completo fornecido pela empresa (ex.: …/d/nome-da-empresa).',
        ),
      );
    }

    final empresaAsync = ref.watch(_empresaBySlugProvider(widget.slug));

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: empresaAsync.when(
        data: (empresa) {
          if (empresa == null) {
            return const _PublicMessagePage(
              icon: Icons.search_off_outlined,
              title: 'Canal não encontrado',
              message:
                  'Não encontramos uma empresa ativa com este endereço. Verifique o link ou o QR Code e tente novamente.',
            );
          }
          if (!empresa.ativo) {
            return const _PublicMessagePage(
              icon: Icons.pause_circle_outline,
              title: 'Canal temporariamente indisponível',
              message: 'Este canal de denúncias está inativo no momento. Entre em contato por outro meio oficial da empresa, se necessário.',
            );
          }
          if (!empresa.permitirAnonima && !empresa.permitirIdentificada) {
            return const _PublicMessagePage(
              icon: Icons.block,
              title: 'Denúncias não disponíveis',
              message: 'Esta empresa não está aceitando novas denúncias por este canal. Procure outro canal oficial de atendimento.',
            );
          }
          final baseTheme = Theme.of(context);
          final branded = themeForPublicBranding(
            base: baseTheme,
            primaria: parseHexColor(empresa.corPrimariaHex),
            secundaria: parseHexColor(empresa.corSecundariaHex),
          );
          return Theme(
            data: branded,
            child: _buildForm(context, empresa),
          );
        },
        loading: () => const LoadingView(message: 'Carregando canal seguro…'),
        error: (e, _) => ErrorDisplay(
          message: 'Não foi possível carregar o canal.\n$e',
          onRetry: () => ref.invalidate(_empresaBySlugProvider(widget.slug)),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context, Empresa empresa) {
    final scheme = Theme.of(context).colorScheme;
    final tipo = _tipoEfetivo(empresa);
    final mostrarSeletorTipo = empresa.permitirAnonima && empresa.permitirIdentificada;
    final unidadesAsync = ref.watch(_unidadesEmpresaProvider(empresa.id));
    final unidades = unidadesAsync.valueOrNull ?? const <UnidadeEmpresa>[];
    UnidadeEmpresa? unidadePadrao;
    if (unidades.length == 1) {
      unidadePadrao = unidades.first;
    } else if (widget.unidadeSlugQuery != null && widget.unidadeSlugQuery!.trim().isNotEmpty) {
      final q = widget.unidadeSlugQuery!.trim().toLowerCase();
      for (final u in unidades) {
        if (u.slug.toLowerCase() == q) {
          unidadePadrao = u;
          break;
        }
      }
    }
    final unidadeEfetiva = _unidadeSelecionada ?? unidadePadrao;

    return CustomScrollView(
      slivers: [
        SliverAppBar.large(
          pinned: true,
          title: Text(empresa.nomeExibicaoPublico),
          backgroundColor: scheme.surface,
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 8),
                    if (empresa.logoUrl != null && empresa.logoUrl!.isNotEmpty)
                      Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: WebSafeNetworkImage(
                            imageUrl: empresa.logoUrl!,
                            height: 72,
                            fit: BoxFit.contain,
                            loadingPlaceholder: SizedBox(
                              height: 72,
                              width: 120,
                              child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: scheme.primary)),
                            ),
                            errorWidget: Icon(Icons.business, size: 56, color: scheme.primary),
                          ),
                        ),
                      )
                    else
                      Icon(Icons.verified_user_outlined, size: 56, color: scheme.primary),
                    const SizedBox(height: 20),
                    Text(
                      empresa.nomeExibicaoPublico,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                          ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      empresa.mensagemAcolhimento ??
                          'Sua manifestação é tratada com confidencialidade. O registro oficial fica no sistema da empresa.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Confidencialidade e canal seguro',
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '• Denúncia anônima: não pedimos nome nem contato obrigatório; evite dados que o identifiquem na mensagem, se quiser máximo anonimato.\n'
                              '• Política de não retaliação: o canal existe para ouvir com seriedade; retaliação a quem relata é inaceitável e deve ser tratada pela governança da empresa.\n'
                              '• Ao final, guarde protocolo e PIN em local seguro — são a forma de acompanhar o caso sem criar conta.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    height: 1.45,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    if (unidades.isNotEmpty) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Filial da denúncia', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<UnidadeEmpresa?>(
                        // ignore: deprecated_member_use
                        value: unidadeEfetiva,
                        decoration: InputDecoration(
                          labelText: unidades.length > 1
                              ? 'Escolha a filial (opcional)'
                              : 'Filial (opcional)',
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          if (unidades.length > 1)
                            const DropdownMenuItem<UnidadeEmpresa?>(
                              value: null,
                              child: Text('Toda a empresa / não especificado'),
                            ),
                          ...unidades.map(
                            (u) => DropdownMenuItem<UnidadeEmpresa?>(
                              value: u,
                              child: Text(u.nome),
                            ),
                          ),
                        ],
                        onChanged: _loading
                            ? null
                            : (v) => setState(() => _unidadeSelecionada = v),
                      ),
                      const SizedBox(height: 20),
                    ],
                    Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Tipo de denúncia', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                          const SizedBox(height: 10),
                          if (mostrarSeletorTipo)
                            SegmentedButton<TipoDenuncia>(
                              segments: const [
                                ButtonSegment(
                                  value: TipoDenuncia.anonima,
                                  label: Text('Anônima'),
                                  icon: Icon(Icons.visibility_off_outlined),
                                ),
                                ButtonSegment(
                                  value: TipoDenuncia.identificada,
                                  label: Text('Identificada'),
                                  icon: Icon(Icons.badge_outlined),
                                ),
                              ],
                              selected: {_tipo},
                              onSelectionChanged: _loading
                                  ? null
                                  : (s) => setState(() => _tipo = s.first),
                            )
                          else
                            Chip(
                              avatar: Icon(
                                tipo == TipoDenuncia.anonima ? Icons.visibility_off_outlined : Icons.badge_outlined,
                                size: 18,
                              ),
                              label: Text(
                                tipo == TipoDenuncia.anonima
                                    ? 'Denúncia anônima (definido pela empresa)'
                                    : 'Denúncia identificada (definido pela empresa)',
                              ),
                            ),
                          const SizedBox(height: 20),
                          DropdownButtonFormField<CategoriaDenuncia>(
                            // ignore: deprecated_member_use
                            value: _categoria,
                            decoration: const InputDecoration(labelText: 'Categoria'),
                            items: CategoriaDenuncia.values
                                .map((e) => DropdownMenuItem(value: e, child: Text(e.labelPt)))
                                .toList(),
                            onChanged: _loading
                                ? null
                                : (v) => setState(() => _categoria = v ?? _categoria),
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<PrioridadeDenuncia>(
                            // ignore: deprecated_member_use
                            value: _prioridade,
                            decoration: const InputDecoration(labelText: 'Prioridade'),
                            items: PrioridadeDenuncia.values
                                .map((e) => DropdownMenuItem(value: e, child: Text(e.labelPt)))
                                .toList(),
                            onChanged: _loading
                                ? null
                                : (v) => setState(() => _prioridade = v ?? _prioridade),
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _localCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Local / setor',
                              hintText: 'Opcional',
                            ),
                            textCapitalization: TextCapitalization.sentences,
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _mensagemCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Descrição da denúncia',
                              alignLabelWithHint: true,
                              hintText: 'Descreva os fatos com o máximo de detalhes possível.',
                            ),
                            maxLines: 6,
                            validator: (v) {
                              if (v == null || v.trim().length < 10) {
                                return 'Mínimo 10 caracteres.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _loading ? null : _pickImage,
                                  icon: const Icon(Icons.add_photo_alternate_outlined),
                                  label: Text(
                                    _imgBytes == null ? 'Anexar imagem (opcional)' : 'Trocar imagem',
                                  ),
                                ),
                              ),
                              if (_imgBytes != null) ...[
                                const SizedBox(width: 8),
                                IconButton(
                                  onPressed: _loading ? null : _removerImagem,
                                  icon: const Icon(Icons.delete_outline),
                                  tooltip: 'Remover anexo',
                                ),
                              ],
                            ],
                          ),
                          if (_imgBytes != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                'Imagem anexada (${(_imgBytes!.length / 1024).toStringAsFixed(0)} KB)',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.primary),
                              ),
                            ),
                          if (tipo == TipoDenuncia.anonima) ...[
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _emailContatoAnonCtrl,
                              decoration: const InputDecoration(
                                labelText: 'E-mail para contato (opcional)',
                                hintText: 'Se quiser retorno sem identificar-se no texto',
                              ),
                              keyboardType: TextInputType.emailAddress,
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) return null;
                                final ok = RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(v.trim());
                                return ok ? null : 'E-mail inválido';
                              },
                            ),
                          ],
                          if (tipo == TipoDenuncia.identificada) ...[
                            const SizedBox(height: 20),
                            TextFormField(
                              controller: _nomeCtrl,
                              decoration: const InputDecoration(labelText: 'Nome completo'),
                              textCapitalization: TextCapitalization.words,
                              validator: (v) =>
                                  tipo == TipoDenuncia.identificada && (v == null || v.trim().isEmpty)
                                      ? 'Obrigatório para denúncia identificada'
                                      : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _telCtrl,
                              decoration: const InputDecoration(labelText: 'Telefone'),
                              keyboardType: TextInputType.phone,
                              validator: (v) =>
                                  tipo == TipoDenuncia.identificada && (v == null || v.trim().isEmpty)
                                      ? 'Obrigatório'
                                      : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _emailCtrl,
                              decoration: const InputDecoration(
                                labelText: 'E-mail',
                                hintText: 'Opcional',
                              ),
                              keyboardType: TextInputType.emailAddress,
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) return null;
                                final ok = RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(v.trim());
                                return ok ? null : 'E-mail inválido';
                              },
                            ),
                          ],
                          if (empresa.politicaPrivacidadeUrl != null && empresa.politicaPrivacidadeUrl!.trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () async {
                                  final u = Uri.tryParse(empresa.politicaPrivacidadeUrl!.trim());
                                  if (u != null) {
                                    await launchExternalUri(u);
                                  }
                                },
                                icon: const Icon(Icons.policy_outlined, size: 18),
                                label: const Text('Abrir política de privacidade'),
                              ),
                            ),
                          ],
                          if (empresa.retencaoTexto != null && empresa.retencaoTexto!.trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              empresa.retencaoTexto!,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    height: 1.35,
                                  ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          CheckboxListTile(
                            value: _consent,
                            onChanged: _loading ? null : (v) => setState(() => _consent = v ?? false),
                            title: Text(
                              empresa.consentimentoTexto?.trim().isNotEmpty == true
                                  ? empresa.consentimentoTexto!.trim()
                                  : 'Declaro ciência de que os dados informados serão usados para análise interna e tratamento desta manifestação, conforme políticas da empresa e legislação aplicável.',
                              style: const TextStyle(fontSize: 13, height: 1.35),
                            ),
                            controlAffinity: ListTileControlAffinity.leading,
                            contentPadding: EdgeInsets.zero,
                          ),
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: _loading ? null : () => _submit(empresa),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                            ),
                            child: _loading
                                ? const SizedBox(
                                    height: 22,
                                    width: 22,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Text('Enviar denúncia'),
                          ),
                          const SizedBox(height: 16),
                          TextButton.icon(
                            onPressed: () => context.push('/d/${widget.slug}/apoio-psico'),
                            icon: const Icon(Icons.psychology_outlined),
                            label: const Text('Apoio psicológico anônimo'),
                          ),
                          TextButton.icon(
                            onPressed: () => context.push('/d/${widget.slug}/politicas'),
                            icon: const Icon(Icons.policy_outlined),
                            label: const Text('Políticas publicadas'),
                          ),
                          if (empresa.rodapeTexto != null && empresa.rodapeTexto!.trim().isNotEmpty) ...[
                            const SizedBox(height: 24),
                            Text(
                              empresa.rodapeTexto!,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.outline),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

final _empresaBySlugProvider = FutureProvider.autoDispose.family<Empresa?, String>((ref, slug) async {
  return ref.watch(empresaRepositoryProvider).getBySlug(slug);
});

final _unidadesEmpresaProvider = StreamProvider.autoDispose.family<List<UnidadeEmpresa>, String>((ref, empresaId) {
  if (empresaId.isEmpty) return Stream.value(const <UnidadeEmpresa>[]);
  return ref.watch(unidadeEmpresaRepositoryProvider).streamAtivasOrdenadas(empresaId);
});

class _PublicMessagePage extends StatelessWidget {
  const _PublicMessagePage({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 64, color: scheme.primary),
                const SizedBox(height: 20),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

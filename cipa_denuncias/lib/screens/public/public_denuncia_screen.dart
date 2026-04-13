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

/// Paleta padrão verde/branco quando a empresa não define cor primária (hex ausente ou inválido).
const Color _kPublicoVerde = Color(0xFF166534);
const Color _kPublicoVerdeAcento = Color(0xFF22C55E);
const Color _kPublicoFundo = Color(0xFFF8FAF8);
const Color _kPublicoContainerVerde = Color(0xFFD1FAE5);

ThemeData _temaCanalPublico(ThemeData base, Empresa empresa) {
  final primariaParse = parseHexColor(empresa.corPrimariaHex);
  final secundariaParse = parseHexColor(empresa.corSecundariaHex);
  final usarVerdeBrancoPadrao = primariaParse == null;
  final prim = primariaParse ?? _kPublicoVerde;
  final sec = secundariaParse ??
      (usarVerdeBrancoPadrao
          ? _kPublicoVerdeAcento
          : base.colorScheme.secondary);
  var t = themeForPublicBranding(base: base, primaria: prim, secundaria: sec);
  if (usarVerdeBrancoPadrao) {
    t = t.copyWith(
      scaffoldBackgroundColor: Colors.white,
      colorScheme: t.colorScheme.copyWith(
        surface: _kPublicoFundo,
        onPrimary: Colors.white,
        primaryContainer: _kPublicoContainerVerde,
        surfaceContainerHighest: const Color(0xFFE5E7EB),
      ),
    );
  }
  return t;
}

String _labelAssuntoPublico(CategoriaDenuncia e) {
  switch (e) {
    case CategoriaDenuncia.assedio:
      return 'Assédio ou abuso';
    case CategoriaDenuncia.seguranca:
      return 'Segurança no trabalho';
    case CategoriaDenuncia.acidente:
      return 'Acidente ou quase acidente';
    case CategoriaDenuncia.epi:
      return 'EPI ou equipamento';
    case CategoriaDenuncia.conduta:
      return 'Conduta ou convivência';
    case CategoriaDenuncia.outro:
      return 'Outro assunto';
  }
}

class PublicDenunciaScreen extends ConsumerStatefulWidget {
  const PublicDenunciaScreen(
      {super.key, required this.slug, this.unidadeSlugQuery});

  final String slug;

  /// Unidade opcional via `?u=slug-da-unidade` (retrocompatível).
  final String? unidadeSlugQuery;

  @override
  ConsumerState<PublicDenunciaScreen> createState() =>
      _PublicDenunciaScreenState();
}

class _PublicDenunciaScreenState extends ConsumerState<PublicDenunciaScreen> {
  static const int _totalPassos = 4;

  final ScrollController _scrollController = ScrollController();
  int _passo = 0;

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

  /// Erros exibidos junto ao campo/bloco (evitar depender só do SnackBar).
  String? _erroMensagem;
  String? _erroNome;
  String? _erroTelefone;
  String? _erroEmailIdent;
  String? _erroEmailAnon;
  String? _erroConsentimento;

  @override
  void initState() {
    super.initState();
    _mensagemCtrl.addListener(() {
      if (_erroMensagem != null) setState(() => _erroMensagem = null);
    });
    _nomeCtrl.addListener(() {
      if (_erroNome != null) setState(() => _erroNome = null);
    });
    _telCtrl.addListener(() {
      if (_erroTelefone != null) setState(() => _erroTelefone = null);
    });
    _emailCtrl.addListener(() {
      if (_erroEmailIdent != null) setState(() => _erroEmailIdent = null);
    });
    _emailContatoAnonCtrl.addListener(() {
      if (_erroEmailAnon != null) setState(() => _erroEmailAnon = null);
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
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

  static bool _emailFormatoValido(String v) {
    return RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(v.trim());
  }

  String _legendaUrgenciaAmigavel(PrioridadeDenuncia e) {
    switch (e) {
      case PrioridadeDenuncia.baixa:
        return 'Não é urgente';
      case PrioridadeDenuncia.media:
        return 'É importante';
      case PrioridadeDenuncia.alta:
        return 'É bem urgente';
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _irParaPasso(int p) {
    final n = p.clamp(0, _totalPassos - 1);
    setState(() {
      _passo = n;
      if (n != _totalPassos - 1) _erroConsentimento = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  bool _validarDescricao() {
    if (_mensagemCtrl.text.trim().length < 10) {
      setState(() {
        _erroMensagem =
            'Escreva um pouco mais (no mínimo 10 letras ou números).';
      });
      return false;
    }
    setState(() => _erroMensagem = null);
    return true;
  }

  bool _validarContato(Empresa empresa) {
    final tipo = _tipoEfetivo(empresa);
    var ok = true;
    if (tipo == TipoDenuncia.identificada) {
      if (_nomeCtrl.text.trim().isEmpty) {
        _erroNome = 'Escreva seu nome completo.';
        ok = false;
      } else {
        _erroNome = null;
      }
      if (_telCtrl.text.trim().isEmpty) {
        _erroTelefone = 'Informe um telefone (com DDD).';
        ok = false;
      } else {
        _erroTelefone = null;
      }
    } else {
      _erroNome = null;
      _erroTelefone = null;
    }
    final eId = _emailCtrl.text.trim();
    if (tipo == TipoDenuncia.identificada &&
        eId.isNotEmpty &&
        !_emailFormatoValido(eId)) {
      _erroEmailIdent = 'E-mail não parece certo. Corrija ou apague.';
      ok = false;
    } else {
      _erroEmailIdent = null;
    }
    final eAnon = _emailContatoAnonCtrl.text.trim();
    if (tipo == TipoDenuncia.anonima &&
        eAnon.isNotEmpty &&
        !_emailFormatoValido(eAnon)) {
      _erroEmailAnon = 'E-mail não parece certo. Corrija ou apague.';
      ok = false;
    } else {
      _erroEmailAnon = null;
    }
    setState(() {});
    return ok;
  }

  bool _validarPassoAtual(Empresa empresa) {
    switch (_passo) {
      case 0:
        return true;
      case 1:
        return _validarDescricao();
      case 2:
        return _validarContato(empresa);
      case 3:
        return true;
      default:
        return true;
    }
  }

  bool _validarAntesEnviar(Empresa empresa) {
    if (!_validarDescricao()) {
      _irParaPasso(1);
      return false;
    }
    if (!_validarContato(empresa)) {
      _irParaPasso(2);
      return false;
    }
    if (!_consent) {
      setState(() {
        _erroConsentimento = 'Marque a caixa abaixo para poder enviar.';
      });
      return false;
    }
    setState(() => _erroConsentimento = null);
    return true;
  }

  void _avancar(Empresa empresa) {
    if (_loading) return;
    if (!_validarPassoAtual(empresa)) return;
    if (_passo < _totalPassos - 1) {
      _irParaPasso(_passo + 1);
    }
  }

  void _voltar() {
    if (_loading) return;
    if (_passo > 0) _irParaPasso(_passo - 1);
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
    if (!_validarAntesEnviar(empresa)) return;

    final tipo = _tipoEfetivo(empresa);

    setState(() {
      _envioEmAndamento = true;
      _loading = true;
    });

    try {
      final service = ref.read(denunciaSubmitServiceProvider);
      final unidadeEfetivaEnvio = _unidadeSelecionada ??
          () {
            final list =
                ref.read(_unidadesEmpresaProvider(empresa.id)).valueOrNull ??
                    const <UnidadeEmpresa>[];
            if (list.length == 1) return list.first;
            if (widget.unidadeSlugQuery != null &&
                widget.unidadeSlugQuery!.trim().isNotEmpty) {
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
          emailContatoOpcional:
              tipo == TipoDenuncia.anonima ? _emailContatoAnonCtrl.text : null,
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
      _snack(e.message);
    } catch (e) {
      if (!mounted) return;
      _snack('Erro ao enviar: $e');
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
              message:
                  'Este canal de denúncias está inativo no momento. Entre em contato por outro meio oficial da empresa, se necessário.',
            );
          }
          if (!empresa.permitirAnonima && !empresa.permitirIdentificada) {
            return const _PublicMessagePage(
              icon: Icons.block,
              title: 'Denúncias não disponíveis',
              message:
                  'Esta empresa não está aceitando novas denúncias por este canal. Procure outro canal oficial de atendimento.',
            );
          }
          final baseTheme = Theme.of(context);
          final branded = _temaCanalPublico(baseTheme, empresa);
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
    final mostrarSeletorTipo =
        empresa.permitirAnonima && empresa.permitirIdentificada;
    final unidadesAsync = ref.watch(_unidadesEmpresaProvider(empresa.id));
    final unidades = unidadesAsync.valueOrNull ?? const <UnidadeEmpresa>[];
    UnidadeEmpresa? unidadePadrao;
    if (unidades.length == 1) {
      unidadePadrao = unidades.first;
    } else if (widget.unidadeSlugQuery != null &&
        widget.unidadeSlugQuery!.trim().isNotEmpty) {
      final q = widget.unidadeSlugQuery!.trim().toLowerCase();
      for (final u in unidades) {
        if (u.slug.toLowerCase() == q) {
          unidadePadrao = u;
          break;
        }
      }
    }
    final unidadeEfetiva = _unidadeSelecionada ?? unidadePadrao;

    final titulosPasso = [
      'Sobre o que aconteceu?',
      'Conte o que aconteceu',
      'Sigilo ou seu nome',
      'Conferir e enviar',
    ];
    final fundoVerdeBranco = parseHexColor(empresa.corPrimariaHex) == null;

    return CustomScrollView(
      controller: _scrollController,
      slivers: [
        SliverAppBar.large(
          pinned: true,
          title: Text(empresa.nomeExibicaoPublico),
          backgroundColor: fundoVerdeBranco ? Colors.white : scheme.surface,
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ColoredBox(
                  color: fundoVerdeBranco ? _kPublicoFundo : Colors.transparent,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 8),
                        if (empresa.logoUrl != null &&
                            empresa.logoUrl!.isNotEmpty)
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
                                  child: Center(
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: scheme.primary)),
                                ),
                                errorWidget: Icon(Icons.business,
                                    size: 56, color: scheme.primary),
                              ),
                            ),
                          )
                        else
                          Icon(Icons.verified_user_outlined,
                              size: 56, color: scheme.primary),
                        const SizedBox(height: 16),
                        Text(
                          empresa.nomeExibicaoPublico,
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.5,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          empresa.mensagemAcolhimento ??
                              'Este canal é seguro. Sua mensagem será registrada para a empresa analisar com responsabilidade.',
                          textAlign: TextAlign.center,
                          style:
                              Theme.of(context).textTheme.bodyLarge?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    height: 1.45,
                                  ),
                        ),
                        const SizedBox(height: 20),
                        _ConfiancaCard(
                          scheme: scheme,
                          permitirAnonima: empresa.permitirAnonima,
                          permitirIdentificada: empresa.permitirIdentificada,
                        ),
                        const SizedBox(height: 20),
                        _PassoHeader(
                          passoAtual: _passo + 1,
                          total: _totalPassos,
                          titulo: titulosPasso[_passo],
                          scheme: scheme,
                        ),
                        const SizedBox(height: 16),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          child: KeyedSubtree(
                            key: ValueKey<int>(_passo),
                            child: _buildConteudoPasso(
                              context,
                              empresa: empresa,
                              tipo: tipo,
                              mostrarSeletorTipo: mostrarSeletorTipo,
                              unidades: unidades,
                              unidadeEfetiva: unidadeEfetiva,
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        _BarraNavegacaoPasso(
                          passo: _passo,
                          totalPassos: _totalPassos,
                          loading: _loading,
                          onVoltar: _voltar,
                          onContinuar: () => _avancar(empresa),
                          onEnviar: () => _submit(empresa),
                        ),
                        const SizedBox(height: 20),
                        TextButton.icon(
                          onPressed: _loading
                              ? null
                              : () =>
                                  context.push('/d/${widget.slug}/apoio-psico'),
                          icon: const Icon(Icons.psychology_outlined),
                          label: const Text('Apoio psicológico anônimo'),
                        ),
                        TextButton.icon(
                          onPressed: _loading
                              ? null
                              : () =>
                                  context.push('/d/${widget.slug}/politicas'),
                          icon: const Icon(Icons.policy_outlined),
                          label: const Text('Políticas publicadas'),
                        ),
                        if (empresa.rodapeTexto != null &&
                            empresa.rodapeTexto!.trim().isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(
                            empresa.rodapeTexto!,
                            textAlign: TextAlign.center,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: scheme.outline),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildConteudoPasso(
    BuildContext context, {
    required Empresa empresa,
    required TipoDenuncia tipo,
    required bool mostrarSeletorTipo,
    required List<UnidadeEmpresa> unidades,
    required UnidadeEmpresa? unidadeEfetiva,
  }) {
    switch (_passo) {
      case 0:
        return _passo1AssuntoEUrgencia(context);
      case 1:
        return _passo2DescricaoEOpcionais(
          context,
          unidades: unidades,
          unidadeEfetiva: unidadeEfetiva,
        );
      case 2:
        return _passo3SigiloOuIdentificacao(
          context,
          tipo: tipo,
          mostrarSeletorTipo: mostrarSeletorTipo,
        );
      case 3:
        return _passo4RevisaoEConsentimento(context,
            empresa: empresa, tipo: tipo);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _passo1AssuntoEUrgencia(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Primeiro o assunto e o quanto isso é urgente. Você pode mudar antes de enviar.',
          style: tt.bodyMedium
              ?.copyWith(color: scheme.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 20),
        Text('Assunto',
            style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        _AssuntoGrid(
          valor: _categoria,
          onChanged: _loading ? null : (v) => setState(() => _categoria = v),
        ),
        const SizedBox(height: 22),
        Text('É urgente?',
            style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(
          'Isso só ajuda a empresa a saber o que olhar primeiro. Não muda o valor da sua denúncia.',
          style: tt.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant, height: 1.35),
        ),
        const SizedBox(height: 12),
        _UrgenciaLinha(
          valor: _prioridade,
          onChanged: _loading ? null : (v) => setState(() => _prioridade = v),
        ),
      ],
    );
  }

  Widget _passo2DescricaoEOpcionais(
    BuildContext context, {
    required List<UnidadeEmpresa> unidades,
    required UnidadeEmpresa? unidadeEfetiva,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Agora é só contar o que aconteceu. Pode escrever do seu jeito — errar português não importa.',
          style: tt.bodyMedium
              ?.copyWith(color: scheme.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(Icons.edit_note, color: scheme.primary, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Fale como você falaria para um colega de confiança.',
                  style: tt.bodyMedium?.copyWith(
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _mensagemCtrl,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: 'O que aconteceu?',
            alignLabelWithHint: true,
            hintText: 'Dia, horário, lugar, o que viu ou ouviu…',
            border: const OutlineInputBorder(),
            helperText: 'Precisa ter pelo menos 10 letras ou números.',
            errorText: _erroMensagem,
            errorMaxLines: 3,
          ),
          enabled: !_loading,
        ),
        const SizedBox(height: 14),
        _ExemplosDescricaoCard(scheme: scheme),
        const SizedBox(height: 8),
        Material(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
          child: ExpansionTile(
            title: Text(
              'Adicionar mais detalhes (opcional)',
              style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              'Filial, lugar, foto… só se quiser.',
              style: tt.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (unidades.isNotEmpty) ...[
                      DropdownButtonFormField<UnidadeEmpresa?>(
                        // ignore: deprecated_member_use
                        value: unidadeEfetiva,
                        decoration: InputDecoration(
                          labelText: unidades.length > 1
                              ? 'Filial (se souber)'
                              : 'Filial (opcional)',
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          if (unidades.length > 1)
                            const DropdownMenuItem<UnidadeEmpresa?>(
                              value: null,
                              child: Text('Não sei / toda a empresa'),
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
                      const SizedBox(height: 14),
                    ],
                    TextField(
                      controller: _localCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Onde aconteceu?',
                        hintText: 'Ex.: setor, obra, loja…',
                        border: OutlineInputBorder(),
                      ),
                      textCapitalization: TextCapitalization.sentences,
                      enabled: !_loading,
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _loading ? null : _pickImage,
                            icon:
                                const Icon(Icons.add_photo_alternate_outlined),
                            label: Text(
                              _imgBytes == null
                                  ? 'Colocar uma foto'
                                  : 'Trocar foto',
                            ),
                          ),
                        ),
                        if (_imgBytes != null) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            onPressed: _loading ? null : _removerImagem,
                            icon: const Icon(Icons.delete_outline),
                            tooltip: 'Tirar foto',
                          ),
                        ],
                      ],
                    ),
                    if (_imgBytes != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Foto anexada (${(_imgBytes!.length / 1024).toStringAsFixed(0)} KB)',
                          style: tt.bodySmall?.copyWith(color: scheme.primary),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _passo3SigiloOuIdentificacao(
    BuildContext context, {
    required TipoDenuncia tipo,
    required bool mostrarSeletorTipo,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (mostrarSeletorTipo) ...[
          Text(
            'Escolha como quer enviar. Você pode voltar e mudar antes de enviar.',
            style: tt.bodyMedium
                ?.copyWith(color: scheme.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 14),
          _TipoEscolhaGrande(
            valor: _tipo,
            onChanged: _loading
                ? null
                : (t) => setState(() {
                      _tipo = t;
                      _erroNome = null;
                      _erroTelefone = null;
                      _erroEmailIdent = null;
                      _erroEmailAnon = null;
                    }),
          ),
          const SizedBox(height: 20),
        ] else ...[
          Card(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(
                    tipo == TipoDenuncia.anonima
                        ? Icons.visibility_off_outlined
                        : Icons.badge_outlined,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tipo == TipoDenuncia.anonima
                          ? 'A empresa pediu só denúncia em sigilo: aqui não precisa colocar nome nem telefone.'
                          : 'A empresa pediu denúncia com nome: você precisa informar nome e telefone abaixo.',
                      style: tt.bodyMedium?.copyWith(height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
        if (tipo == TipoDenuncia.identificada) ...[
          TextField(
            controller: _nomeCtrl,
            decoration: InputDecoration(
              labelText: 'Seu nome completo',
              border: const OutlineInputBorder(),
              errorText: _erroNome,
              errorMaxLines: 2,
            ),
            textCapitalization: TextCapitalization.words,
            enabled: !_loading,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _telCtrl,
            decoration: InputDecoration(
              labelText: 'Telefone (com DDD)',
              border: const OutlineInputBorder(),
              helperText: 'Para a empresa poder falar com você.',
              errorText: _erroTelefone,
              errorMaxLines: 2,
            ),
            keyboardType: TextInputType.phone,
            enabled: !_loading,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _emailCtrl,
            decoration: InputDecoration(
              labelText: 'E-mail (se quiser)',
              hintText: 'Pode deixar em branco',
              border: const OutlineInputBorder(),
              errorText: _erroEmailIdent,
              errorMaxLines: 2,
            ),
            keyboardType: TextInputType.emailAddress,
            enabled: !_loading,
          ),
        ],
        if (tipo == TipoDenuncia.anonima) ...[
          TextField(
            controller: _emailContatoAnonCtrl,
            decoration: InputDecoration(
              labelText: 'E-mail para resposta (se quiser)',
              hintText: 'Só se quiser notícias sem dar seu nome aqui',
              border: const OutlineInputBorder(),
              errorText: _erroEmailAnon,
              errorMaxLines: 2,
            ),
            keyboardType: TextInputType.emailAddress,
            enabled: !_loading,
          ),
        ],
      ],
    );
  }

  Widget _passo4RevisaoEConsentimento(BuildContext context,
      {required Empresa empresa, required TipoDenuncia tipo}) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final msg = _mensagemCtrl.text.trim();
    final resumoMsg = msg.length > 160 ? '${msg.substring(0, 160)}…' : msg;

    final consentimentoCompleto = empresa.consentimentoTexto
                ?.trim()
                .isNotEmpty ==
            true
        ? empresa.consentimentoTexto!.trim()
        : 'Declaro ciência de que os dados informados serão usados para análise interna e tratamento desta manifestação, conforme políticas da empresa e legislação aplicável.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Veja o resumo. Se estiver certo, marque o aceite e envie.',
          style: tt.bodyMedium
              ?.copyWith(color: scheme.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 14),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side:
                BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
          ),
          color: scheme.surface.withValues(alpha: 0.98),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Resumo rápido',
                  style: tt.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: 10),
                _LinhaRevisao(
                    rotulo: 'Assunto', valor: _labelAssuntoPublico(_categoria)),
                _LinhaRevisao(
                    rotulo: 'Urgência',
                    valor: _legendaUrgenciaAmigavel(_prioridade)),
                _LinhaRevisao(
                  rotulo: 'Envio',
                  valor: tipo == TipoDenuncia.anonima
                      ? 'Em sigilo (sem seu nome no cadastro)'
                      : 'Com seu nome e telefone',
                ),
                if (tipo == TipoDenuncia.identificada &&
                    _nomeCtrl.text.trim().isNotEmpty)
                  _LinhaRevisao(rotulo: 'Nome', valor: _nomeCtrl.text.trim()),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: scheme.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.article_outlined,
                              color: scheme.primary, size: 22),
                          const SizedBox(width: 8),
                          Text(
                            'O que você contou',
                            style: tt.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        resumoMsg.isEmpty ? '—' : resumoMsg,
                        style: tt.bodyMedium?.copyWith(height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (_erroConsentimento != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.errorContainer.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _erroConsentimento!,
              style: tt.bodyMedium?.copyWith(
                color: scheme.onErrorContainer,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        CheckboxListTile(
          value: _consent,
          onChanged: _loading
              ? null
              : (v) => setState(() {
                    _consent = v ?? false;
                    if (_consent) _erroConsentimento = null;
                  }),
          title: Text(
            'Autorizo o uso dos dados só para tratar esta denúncia, como a lei e as regras da empresa permitem.',
            style: const TextStyle(fontSize: 15, height: 1.35),
          ),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
        ExpansionTile(
          title: Text(
            'Ler o texto completo do aceite',
            style: tt.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: scheme.primary,
            ),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                consentimentoCompleto,
                style: tt.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant, height: 1.4),
              ),
            ),
          ],
        ),
        if (empresa.politicaPrivacidadeUrl != null &&
            empresa.politicaPrivacidadeUrl!.trim().isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () async {
                final u = Uri.tryParse(empresa.politicaPrivacidadeUrl!.trim());
                if (u != null) await launchExternalUri(u);
              },
              icon: const Icon(Icons.policy_outlined, size: 18),
              label: const Text('Abrir política de privacidade'),
            ),
          ),
        if (empresa.retencaoTexto != null &&
            empresa.retencaoTexto!.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              empresa.retencaoTexto!,
              style: tt.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant, height: 1.35),
            ),
          ),
      ],
    );
  }
}

// --- UI auxiliar (mesmo arquivo; blast radius mínimo) ---

class _ConfiancaCard extends StatelessWidget {
  const _ConfiancaCard({
    required this.scheme,
    required this.permitirAnonima,
    required this.permitirIdentificada,
  });

  final ColorScheme scheme;
  final bool permitirAnonima;
  final bool permitirIdentificada;

  String get _linhaSigilo {
    if (permitirAnonima && permitirIdentificada) {
      return 'Você pode escolher falar em sigilo ou colocar seu nome — conforme as regras deste canal.';
    }
    if (permitirAnonima) {
      return 'Neste canal você pode registrar em sigilo, sem nome obrigatório.';
    }
    return 'Neste canal a empresa pede nome e telefone para registrar a denúncia.';
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Card(
      color: scheme.primaryContainer.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Este canal é para você se sentir seguro',
              style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            _Bullet(
                text: _linhaSigilo,
                scheme: scheme,
                icon: Icons.shield_outlined),
            const SizedBox(height: 8),
            _Bullet(
                text: 'A denúncia será analisada com cuidado pela empresa.',
                scheme: scheme,
                icon: Icons.fact_check_outlined),
            const SizedBox(height: 8),
            _Bullet(
              text:
                  'No final, você recebe um número (protocolo) e um código (PIN) para acompanhar.',
              scheme: scheme,
              icon: Icons.pin_outlined,
            ),
          ],
        ),
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet({required this.text, required this.scheme, required this.icon});

  final String text;
  final ColorScheme scheme;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: scheme.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style:
                Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.35),
          ),
        ),
      ],
    );
  }
}

class _PassoHeader extends StatelessWidget {
  const _PassoHeader({
    required this.passoAtual,
    required this.total,
    required this.titulo,
    required this.scheme,
  });

  final int passoAtual;
  final int total;
  final String titulo;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: passoAtual / total,
                  minHeight: 9,
                  color: scheme.primary,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '$passoAtual de $total',
              style: tt.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700, color: scheme.primary),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          titulo,
          style: tt.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
        ),
      ],
    );
  }
}

class _AssuntoGrid extends StatelessWidget {
  const _AssuntoGrid({required this.valor, required this.onChanged});

  final CategoriaDenuncia valor;
  final ValueChanged<CategoriaDenuncia>? onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final duasColunas = w >= 560;
        final cats = CategoriaDenuncia.values;
        if (!duasColunas) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cats.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _BigSelectableTile(
                  selected: valor == cats[i],
                  onTap: onChanged == null ? null : () => onChanged!(cats[i]),
                  icon: _iconeAssunto(cats[i]),
                  label: _labelAssuntoPublico(cats[i]),
                ),
              ],
            ],
          );
        }
        final linhas = <Widget>[];
        for (var i = 0; i < cats.length; i += 2) {
          final a = cats[i];
          final b = i + 1 < cats.length ? cats[i + 1] : null;
          linhas.add(
            Padding(
              padding: EdgeInsets.only(bottom: i + 2 < cats.length ? 10 : 0),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _BigSelectableTile(
                        selected: valor == a,
                        onTap: onChanged == null ? null : () => onChanged!(a),
                        icon: _iconeAssunto(a),
                        label: _labelAssuntoPublico(a),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: b == null
                          ? const SizedBox.shrink()
                          : _BigSelectableTile(
                              selected: valor == b,
                              onTap: onChanged == null
                                  ? null
                                  : () => onChanged!(b),
                              icon: _iconeAssunto(b),
                              label: _labelAssuntoPublico(b),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: linhas,
        );
      },
    );
  }

  static IconData _iconeAssunto(CategoriaDenuncia e) {
    switch (e) {
      case CategoriaDenuncia.assedio:
        return Icons.sentiment_dissatisfied_outlined;
      case CategoriaDenuncia.seguranca:
        return Icons.health_and_safety_outlined;
      case CategoriaDenuncia.acidente:
        return Icons.warning_amber_outlined;
      case CategoriaDenuncia.epi:
        return Icons.construction_outlined;
      case CategoriaDenuncia.conduta:
        return Icons.groups_outlined;
      case CategoriaDenuncia.outro:
        return Icons.more_horiz;
    }
  }
}

class _BigSelectableTile extends StatelessWidget {
  const _BigSelectableTile({
    required this.selected,
    required this.onTap,
    required this.icon,
    required this.label,
    this.subtitle,
  });

  final bool selected;
  final VoidCallback? onTap;
  final IconData icon;
  final String label;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Material(
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.5)
          : scheme.surface.withValues(alpha: 0.98),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected
              ? scheme.primary
              : scheme.outlineVariant.withValues(alpha: 0.45),
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 26, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        style: tt.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (selected)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child:
                      Icon(Icons.check_circle, color: scheme.primary, size: 22),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UrgenciaLinha extends StatelessWidget {
  const _UrgenciaLinha({required this.valor, required this.onChanged});

  final PrioridadeDenuncia valor;
  final ValueChanged<PrioridadeDenuncia>? onChanged;

  @override
  Widget build(BuildContext context) {
    final items = [
      (PrioridadeDenuncia.baixa, 'Não é urgente', Icons.schedule),
      (PrioridadeDenuncia.media, 'É importante', Icons.flag_outlined),
      (PrioridadeDenuncia.alta, 'É bem urgente', Icons.priority_high),
    ];
    return Column(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _BigSelectableTile(
            selected: valor == items[i].$1,
            onTap: onChanged == null ? null : () => onChanged!(items[i].$1),
            icon: items[i].$3,
            label: items[i].$2,
          ),
        ],
      ],
    );
  }
}

class _TipoEscolhaGrande extends StatelessWidget {
  const _TipoEscolhaGrande({required this.valor, required this.onChanged});

  final TipoDenuncia valor;
  final ValueChanged<TipoDenuncia>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _BigSelectableTile(
          selected: valor == TipoDenuncia.anonima,
          onTap:
              onChanged == null ? null : () => onChanged!(TipoDenuncia.anonima),
          icon: Icons.visibility_off_outlined,
          label: 'Quero ficar em sigilo',
          subtitle:
              'Sem nome neste formulário. Se não quiser ser reconhecido, evite detalhes que identifiquem você no texto.',
        ),
        const SizedBox(height: 10),
        _BigSelectableTile(
          selected: valor == TipoDenuncia.identificada,
          onTap: onChanged == null
              ? null
              : () => onChanged!(TipoDenuncia.identificada),
          icon: Icons.badge_outlined,
          label: 'Quero colocar meu nome',
          subtitle:
              'A empresa verá seu nome e telefone para poder falar com você sobre o caso.',
        ),
      ],
    );
  }
}

class _ExemplosDescricaoCard extends StatelessWidget {
  const _ExemplosDescricaoCard({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Card(
      elevation: 0,
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ideias de frases (pode copiar e mudar)',
              style: tt.labelLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              '• “No dia …, no setor …, aconteceu …”\n'
              '• “Vi … e fiquei com medo / passei mal.”\n'
              '• “Pediram para eu … e eu não achei certo.”',
              style: tt.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant, height: 1.45),
            ),
          ],
        ),
      ),
    );
  }
}

class _LinhaRevisao extends StatelessWidget {
  const _LinhaRevisao({required this.rotulo, required this.valor});

  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              rotulo,
              style: tt.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
              child: Text(valor, style: tt.bodyMedium?.copyWith(height: 1.3))),
        ],
      ),
    );
  }
}

class _BarraNavegacaoPasso extends StatelessWidget {
  const _BarraNavegacaoPasso({
    required this.passo,
    required this.totalPassos,
    required this.loading,
    required this.onVoltar,
    required this.onContinuar,
    required this.onEnviar,
  });

  final int passo;
  final int totalPassos;
  final bool loading;
  final VoidCallback onVoltar;
  final VoidCallback onContinuar;
  final VoidCallback onEnviar;

  @override
  Widget build(BuildContext context) {
    final ultimo = passo >= totalPassos - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!ultimo)
          FilledButton(
            onPressed: loading ? null : onContinuar,
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            child: loading
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Continuar'),
          )
        else
          FilledButton(
            onPressed: loading ? null : onEnviar,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(58),
              textStyle: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: loading
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Enviar denúncia agora'),
          ),
        if (passo > 0) ...[
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: loading ? null : onVoltar,
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50)),
            child: const Text('Voltar'),
          ),
        ],
      ],
    );
  }
}

final _empresaBySlugProvider =
    FutureProvider.autoDispose.family<Empresa?, String>((ref, slug) async {
  return ref.watch(empresaRepositoryProvider).getBySlug(slug);
});

final _unidadesEmpresaProvider = StreamProvider.autoDispose
    .family<List<UnidadeEmpresa>, String>((ref, empresaId) {
  if (empresaId.isEmpty) return Stream.value(const <UnidadeEmpresa>[]);
  return ref
      .watch(unidadeEmpresaRepositoryProvider)
      .streamAtivasOrdenadas(empresaId);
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
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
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

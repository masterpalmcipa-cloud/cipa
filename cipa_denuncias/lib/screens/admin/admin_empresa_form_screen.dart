import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/errors/app_exception.dart';
import '../../models/empresa.dart';
import '../../providers/providers.dart';

/// Extensão e MIME alinhados aos bytes reais (evita PNG salvo como .jpg — imagem quebrada no browser).
String? _logoStorageExtFromBytes(Uint8List bytes) {
  if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
    return 'jpg';
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A) {
    return 'png';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'webp';
  }
  return null;
}

String _contentTypeForLogoExt(String ext) {
  switch (ext) {
    case 'png':
      return 'image/png';
    case 'webp':
      return 'image/webp';
    default:
      return 'image/jpeg';
  }
}

class AdminEmpresaFormScreen extends ConsumerStatefulWidget {
  const AdminEmpresaFormScreen({super.key, this.empresaId});

  final String? empresaId;

  @override
  ConsumerState<AdminEmpresaFormScreen> createState() => _AdminEmpresaFormScreenState();
}

class _AdminEmpresaFormScreenState extends ConsumerState<AdminEmpresaFormScreen> {
  final _nome = TextEditingController();
  final _slug = TextEditingController();
  final _whatsapp = TextEditingController();
  final _mensagem = TextEditingController();
  final _templateWa = TextEditingController();
  final _setor = TextEditingController();
  final _nomeFantasia = TextEditingController();
  final _corPrimaria = TextEditingController();
  final _corSecundaria = TextEditingController();
  final _rodape = TextEditingController();
  final _politicaUrl = TextEditingController();
  final _consentimento = TextEditingController();
  final _retencao = TextEditingController();
  bool _ativo = true;
  bool _anon = true;
  bool _id = true;
  bool _loading = false;
  String? _logoUrl;
  Uint8List? _novaLogo;
  /// Preserva listas de notificação, SaaS, psico/IA etc. ao salvar o formulário (não sobrescrever com vazio).
  Empresa? _empresaCarregada;

  bool get _editando => widget.empresaId != null;

  @override
  void initState() {
    super.initState();
    if (_editando) {
      _carregar();
    }
  }

  Future<void> _carregar() async {
    final e = await ref.read(empresaRepositoryProvider).getById(widget.empresaId!);
    if (e == null || !mounted) return;
    setState(() {
      _empresaCarregada = e;
      _nome.text = e.nome;
      _slug.text = e.slug;
      _whatsapp.text = e.whatsapp;
      _mensagem.text = e.mensagemAcolhimento ?? '';
      _templateWa.text = e.templateWhatsappAlerta ?? '';
      _setor.text = e.setorUnidade ?? '';
      _nomeFantasia.text = e.nomeFantasia ?? '';
      _corPrimaria.text = e.corPrimariaHex ?? '';
      _corSecundaria.text = e.corSecundariaHex ?? '';
      _rodape.text = e.rodapeTexto ?? '';
      _politicaUrl.text = e.politicaPrivacidadeUrl ?? '';
      _consentimento.text = e.consentimentoTexto ?? '';
      _retencao.text = e.retencaoTexto ?? '';
      _ativo = e.ativo;
      _anon = e.permitirAnonima;
      _id = e.permitirIdentificada;
      _logoUrl = e.logoUrl;
    });
  }

  @override
  void dispose() {
    _nome.dispose();
    _slug.dispose();
    _whatsapp.dispose();
    _mensagem.dispose();
    _templateWa.dispose();
    _setor.dispose();
    _nomeFantasia.dispose();
    _corPrimaria.dispose();
    _corSecundaria.dispose();
    _rodape.dispose();
    _politicaUrl.dispose();
    _consentimento.dispose();
    _retencao.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1024, imageQuality: 90);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    setState(() => _novaLogo = bytes);
  }

  Future<String?> _uploadLogo(String empresaId) async {
    if (_novaLogo == null) return _logoUrl;
    final ext = _logoStorageExtFromBytes(_novaLogo!);
    if (ext == null) {
      throw const AppException('Formato de imagem não suportado. Use JPG, PNG ou WebP.');
    }
    final path = 'empresas/$empresaId/logo.$ext';
    final refSt = ref.read(firebaseStorageProvider).ref().child(path);
    await refSt.putData(
      _novaLogo!,
      SettableMetadata(contentType: _contentTypeForLogoExt(ext)),
    );
    return refSt.getDownloadURL();
  }

  Empresa _montarEmpresa({required String id, String? logo}) {
    final base = _empresaCarregada;
    if (base != null) {
      return base.copyWith(
        nome: _nome.text.trim(),
        slug: _slug.text.trim().toLowerCase(),
        whatsapp: _whatsapp.text.trim(),
        logoUrl: logo ?? _logoUrl,
        ativo: _ativo,
        mensagemAcolhimento: _mensagem.text.trim().isEmpty ? null : _mensagem.text.trim(),
        permitirAnonima: _anon,
        permitirIdentificada: _id,
        templateWhatsappAlerta: _templateWa.text.trim().isEmpty ? null : _templateWa.text.trim(),
        setorUnidade: _setor.text.trim().isEmpty ? null : _setor.text.trim(),
        nomeFantasia: _nomeFantasia.text.trim().isEmpty ? null : _nomeFantasia.text.trim(),
        corPrimariaHex: _corPrimaria.text.trim().isEmpty ? null : _corPrimaria.text.trim(),
        corSecundariaHex: _corSecundaria.text.trim().isEmpty ? null : _corSecundaria.text.trim(),
        rodapeTexto: _rodape.text.trim().isEmpty ? null : _rodape.text.trim(),
        politicaPrivacidadeUrl: _politicaUrl.text.trim().isEmpty ? null : _politicaUrl.text.trim(),
        consentimentoTexto: _consentimento.text.trim().isEmpty ? null : _consentimento.text.trim(),
        retencaoTexto: _retencao.text.trim().isEmpty ? null : _retencao.text.trim(),
      );
    }
    return Empresa(
      id: id,
      nome: _nome.text.trim(),
      slug: _slug.text.trim().toLowerCase(),
      whatsapp: _whatsapp.text.trim(),
      logoUrl: logo ?? _logoUrl,
      ativo: _ativo,
      mensagemAcolhimento: _mensagem.text.trim().isEmpty ? null : _mensagem.text.trim(),
      permitirAnonima: _anon,
      permitirIdentificada: _id,
      templateWhatsappAlerta: _templateWa.text.trim().isEmpty ? null : _templateWa.text.trim(),
      setorUnidade: _setor.text.trim().isEmpty ? null : _setor.text.trim(),
      nomeFantasia: _nomeFantasia.text.trim().isEmpty ? null : _nomeFantasia.text.trim(),
      corPrimariaHex: _corPrimaria.text.trim().isEmpty ? null : _corPrimaria.text.trim(),
      corSecundariaHex: _corSecundaria.text.trim().isEmpty ? null : _corSecundaria.text.trim(),
      rodapeTexto: _rodape.text.trim().isEmpty ? null : _rodape.text.trim(),
      politicaPrivacidadeUrl: _politicaUrl.text.trim().isEmpty ? null : _politicaUrl.text.trim(),
      consentimentoTexto: _consentimento.text.trim().isEmpty ? null : _consentimento.text.trim(),
      retencaoTexto: _retencao.text.trim().isEmpty ? null : _retencao.text.trim(),
    );
  }

  Future<void> _salvar() async {
    final usuario = ref.read(currentUsuarioAdminProvider).valueOrNull;
    if (usuario == null || !usuario.ativo) return;
    if (!usuario.podeAdministrarTenant) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sem permissão para alterar o cadastro da empresa.')),
      );
      return;
    }
    if (_editando && !usuario.podeGerenciarEmpresa(widget.empresaId!)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Seu usuário não está vinculado a esta empresa. No Firestore, em usuarios_admin/${usuario.id}, '
            'o campo empresaId deve ser: ${widget.empresaId}.',
          ),
        ),
      );
      return;
    }
    if (_nome.text.trim().isEmpty || _slug.text.trim().isEmpty || _whatsapp.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Preencha nome, slug e WhatsApp.')),
      );
      return;
    }

    if (!_editando && usuario.empresaId.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sua conta já está vinculada a uma empresa. No CIPA há uma empresa por usuário administrativo.',
          ),
        ),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      final repo = ref.read(empresaRepositoryProvider);
      await repo.ensureSlugUnique(_slug.text.trim().toLowerCase(), excludeId: widget.empresaId);

      if (_editando) {
        final id = widget.empresaId!;
        final logo = await _uploadLogo(id);
        await repo.update(_montarEmpresa(id: id, logo: logo));
      } else {
        final base = _montarEmpresa(id: '', logo: null);
        final novoId = await repo.create(base);
        final logo = await _uploadLogo(novoId);
        if (logo != null) {
          await repo.update(_montarEmpresa(id: novoId, logo: logo));
        }
        await ref.read(firestoreProvider).collection('usuarios_admin').doc(usuario.id).update({
          'empresaId': novoId,
        });
      }

      if (!mounted) return;
      context.go('/admin/empresas');
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } on FirebaseException catch (e) {
      if (!mounted) return;
      final msg = e.code == 'permission-denied'
          ? 'Sem permissão no Firestore. Publique as regras (firebase deploy --only firestore:rules) e confira em usuarios_admin se o campo empresaId corresponde a esta empresa.'
          : e.message ?? e.code;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;
    if (usuario != null && !usuario.podeAdministrarTenant) {
      return Scaffold(
        appBar: AppBar(
          title: Text(_editando ? 'Editar empresa' : 'Nova empresa'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => context.go('/admin/empresas'),
          ),
        ),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Apenas administradores do tenant podem editar empresa e canal público. '
              'Usuários operacionais ou somente leitura não têm esta permissão.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_editando ? 'Editar empresa' : 'Nova empresa'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.go('/admin/empresas'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _nome, decoration: const InputDecoration(labelText: 'Nome')),
          const SizedBox(height: 12),
          TextField(controller: _slug, decoration: const InputDecoration(labelText: 'Slug (URL /d/slug)')),
          const SizedBox(height: 12),
          TextField(
            controller: _whatsapp,
            decoration: const InputDecoration(
              labelText: 'WhatsApp corporativo (E.164, ex: 5511999990000)',
            ),
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _mensagem,
            decoration: const InputDecoration(labelText: 'Mensagem de acolhimento'),
            maxLines: 3,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _templateWa,
            decoration: const InputDecoration(
              labelText: 'Template alerta WhatsApp ({{empresa}}, {{protocolo}}, …)',
            ),
            maxLines: 4,
          ),
          const SizedBox(height: 12),
          TextField(controller: _setor, decoration: const InputDecoration(labelText: 'Setor ou unidade (opcional)')),
          const SizedBox(height: 20),
          Text('Canal público / branding', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _nomeFantasia,
            decoration: const InputDecoration(
              labelText: 'Nome fantasia (canal público)',
              hintText: 'Se vazio, usa o nome cadastral',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _corPrimaria,
            decoration: const InputDecoration(
              labelText: 'Cor primária (hex, ex: #1B5E20)',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _corSecundaria,
            decoration: const InputDecoration(
              labelText: 'Cor secundária (hex, opcional)',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _rodape,
            decoration: const InputDecoration(labelText: 'Texto de rodapé (opcional)'),
            maxLines: 2,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _politicaUrl,
            decoration: const InputDecoration(
              labelText: 'URL da política de privacidade',
              hintText: 'https://...',
            ),
            keyboardType: TextInputType.url,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _consentimento,
            decoration: const InputDecoration(
              labelText: 'Texto de consentimento / ciência (LGPD)',
              alignLabelWithHint: true,
            ),
            maxLines: 4,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _retencao,
            decoration: const InputDecoration(
              labelText: 'Texto opcional sobre retenção de dados',
              alignLabelWithHint: true,
            ),
            maxLines: 3,
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            value: _ativo,
            onChanged: _loading ? null : (v) => setState(() => _ativo = v),
            title: const Text('Ativa'),
          ),
          SwitchListTile(
            value: _anon,
            onChanged: _loading ? null : (v) => setState(() => _anon = v),
            title: const Text('Aceita denúncias anônimas'),
          ),
          SwitchListTile(
            value: _id,
            onChanged: _loading ? null : (v) => setState(() => _id = v),
            title: const Text('Aceita denúncias identificadas'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _loading ? null : _pickLogo,
            icon: const Icon(Icons.image_outlined),
            label: Text(_novaLogo != null ? 'Logo selecionada' : 'Selecionar logo'),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _loading ? null : _salvar,
            child: _loading
                ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Salvar'),
          ),
        ],
      ),
    );
  }
}

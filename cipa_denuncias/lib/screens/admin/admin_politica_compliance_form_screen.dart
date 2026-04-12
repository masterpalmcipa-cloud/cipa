import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../models/politica_compliance.dart';
import '../../models/politica_compliance_tipo.dart';
import '../../providers/providers.dart';

/// Criação ou edição de política (`/admin/politicas-compliance/nova` ou `.../:id`).
class AdminPoliticaComplianceFormScreen extends ConsumerStatefulWidget {
  const AdminPoliticaComplianceFormScreen({super.key, this.politicaId});

  /// `null` = nova política.
  final String? politicaId;

  @override
  ConsumerState<AdminPoliticaComplianceFormScreen> createState() => _AdminPoliticaComplianceFormScreenState();
}

class _AdminPoliticaComplianceFormScreenState extends ConsumerState<AdminPoliticaComplianceFormScreen> {
  final _titulo = TextEditingController();
  final _resumo = TextEditingController();
  final _conteudo = TextEditingController();
  final _versao = TextEditingController(text: '1.0');

  PoliticaComplianceTipo _tipo = PoliticaComplianceTipo.codigoConduta;
  bool _ativo = true;
  bool _publicado = false;
  int _ordem = 0;

  PoliticaCompliance? _carregada;
  bool _loading = true;
  String? _erroCarregar;
  bool _salvando = false;

  bool get _isNova => widget.politicaId == null || widget.politicaId!.isEmpty;

  static String _fmtData(DateTime? d) {
    if (d == null) return '—';
    return DateFormat('dd/MM/yyyy HH:mm').format(d.toLocal());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _carregar());
  }

  @override
  void didUpdateWidget(covariant AdminPoliticaComplianceFormScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.politicaId != widget.politicaId) {
      setState(() {
        _loading = true;
        _erroCarregar = null;
        _carregada = null;
      });
      _titulo.clear();
      _resumo.clear();
      _conteudo.clear();
      _versao.text = '1.0';
      _tipo = PoliticaComplianceTipo.codigoConduta;
      _ativo = true;
      _publicado = false;
      _ordem = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => _carregar());
    }
  }

  Future<void> _carregar() async {
    if (_isNova) {
      setState(() {
        _loading = false;
      });
      return;
    }
    final u = ref.read(currentUsuarioAdminProvider).valueOrNull;
    final eid = u?.empresaId ?? '';
    if (eid.isEmpty) {
      setState(() {
        _loading = false;
        _erroCarregar = 'Sessão inválida.';
      });
      return;
    }
    try {
      final p = await ref.read(politicaComplianceRepositoryProvider).getById(eid, widget.politicaId!);
      if (!mounted) return;
      if (p == null) {
        setState(() {
          _loading = false;
          _erroCarregar = 'Política não encontrada.';
        });
        return;
      }
      _carregada = p;
      _titulo.text = p.titulo;
      _resumo.text = p.resumo ?? '';
      _conteudo.text = p.conteudo;
      _versao.text = p.versao;
      _tipo = p.tipo;
      _ativo = p.ativo;
      _publicado = p.publicado;
      _ordem = p.ordem;
      setState(() {
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _erroCarregar = e.toString();
      });
    }
  }

  @override
  void dispose() {
    _titulo.dispose();
    _resumo.dispose();
    _conteudo.dispose();
    _versao.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final usuario = ref.read(currentUsuarioAdminProvider).valueOrNull;
    if (!(usuario?.podeAdministrarTenant ?? false)) return;
    final uid = ref.read(firebaseAuthProvider).currentUser?.uid;
    final eid = usuario?.empresaId ?? '';
    if (uid == null || eid.isEmpty) return;

    final titulo = _titulo.text.trim();
    final conteudo = _conteudo.text;
    final versao = _versao.text.trim();
    if (titulo.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Informe o título.')));
      return;
    }
    if (conteudo.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Informe o conteúdo.')));
      return;
    }
    if (versao.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Informe a versão.')));
      return;
    }

    setState(() => _salvando = true);
    try {
      final repo = ref.read(politicaComplianceRepositoryProvider);
      if (_isNova) {
        final novo = PoliticaCompliance(
          id: '',
          empresaId: eid,
          tipo: _tipo,
          titulo: titulo,
          conteudo: conteudo,
          versao: versao,
          resumo: _resumo.text.trim().isEmpty ? null : _resumo.text.trim(),
          ativo: _ativo,
          publicado: _publicado,
          ordem: _ordem,
        );
        final id = await repo.create(eid, novo, uid);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Política criada.')));
        context.go('/admin/politicas-compliance/$id');
      } else {
        final ant = _carregada!;
        final atualizado = PoliticaCompliance(
          id: ant.id,
          empresaId: eid,
          tipo: _tipo,
          titulo: titulo,
          conteudo: conteudo,
          versao: versao,
          resumo: _resumo.text.trim().isEmpty ? null : _resumo.text.trim(),
          ativo: _ativo,
          publicado: _publicado,
          ordem: _ordem,
          criadoPor: ant.criadoPor,
          atualizadoPor: uid,
          createdAt: ant.createdAt,
          updatedAt: ant.updatedAt,
          dataPublicacao: ant.dataPublicacao,
        );
        await repo.update(eid, atualizado, uid, anterior: ant);
        if (!mounted) return;
        final refreshed = await repo.getById(eid, ant.id);
        if (!mounted) return;
        setState(() => _carregada = refreshed);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Alterações salvas.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao salvar: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;
    final podeEditar = usuario?.podeAdministrarTenant ?? false;
    final readOnly = !podeEditar;

    if (_loading) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Política'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/admin/politicas-compliance'),
          ),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_erroCarregar != null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Política'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/admin/politicas-compliance'),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_erroCarregar!, textAlign: TextAlign.center),
          ),
        ),
      );
    }

    final p = _carregada;
    final tituloAppBar = _isNova
        ? 'Nova política'
        : (readOnly ? 'Política (leitura)' : 'Editar política');

    return Scaffold(
      appBar: AppBar(
        title: Text(tituloAppBar),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/politicas-compliance'),
        ),
        actions: [
          if (podeEditar && !_salvando)
            TextButton(
              onPressed: _salvar,
              child: const Text('Salvar'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (p != null) ...[
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Governança',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: Theme.of(context).colorScheme.primary,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Chip(
                          label: Text(p.publicado ? 'Publicada' : 'Rascunho'),
                          visualDensity: VisualDensity.compact,
                          backgroundColor: p.publicado
                              ? Theme.of(context).colorScheme.primaryContainer
                              : Theme.of(context).colorScheme.surfaceContainerHighest,
                        ),
                        Chip(
                          label: Text(p.ativo ? 'Ativa' : 'Inativa'),
                          visualDensity: VisualDensity.compact,
                        ),
                        Chip(
                          label: Text('v${p.versao}'),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Criada: ${_fmtData(p.createdAt)} · Atualizada: ${_fmtData(p.updatedAt)}'
                      '${p.dataPublicacao != null ? ' · Publicação: ${_fmtData(p.dataPublicacao)}' : ''}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          Text('Tipo', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          DropdownButtonFormField<PoliticaComplianceTipo>(
            value: _tipo, // ignore: deprecated_member_use — controlado por estado
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: PoliticaComplianceTipo.values
                .map(
                  (t) => DropdownMenuItem(
                    value: t,
                    child: Text(t.labelPt),
                  ),
                )
                .toList(),
            onChanged: readOnly
                ? null
                : (v) {
                    if (v != null) setState(() => _tipo = v);
                  },
          ),
          const SizedBox(height: 16),
          Text('Título', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          TextField(
            controller: _titulo,
            readOnly: readOnly,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'Ex.: Código de conduta — visão geral',
            ),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 16),
          Text('Resumo (opcional)', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          TextField(
            controller: _resumo,
            readOnly: readOnly,
            maxLines: 2,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'Uma linha para identificação rápida na lista interna',
            ),
          ),
          const SizedBox(height: 16),
          Text('Conteúdo', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          TextField(
            controller: _conteudo,
            readOnly: readOnly,
            minLines: 12,
            maxLines: 24,
            decoration: const InputDecoration(
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
              hintText: 'Texto integral da política (texto simples).',
            ),
          ),
          const SizedBox(height: 16),
          Text('Versão', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          TextField(
            controller: _versao,
            readOnly: readOnly,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'Ex.: 1.0',
            ),
          ),
          const SizedBox(height: 8),
          if (!readOnly) ...[
            SwitchListTile(
              title: const Text('Ativa'),
              subtitle: const Text('Políticas inativas permanecem no histórico, sem destaque operacional.'),
              value: _ativo,
              onChanged: (v) => setState(() => _ativo = v),
            ),
            SwitchListTile(
              title: const Text('Publicada'),
              subtitle: const Text('Marca o documento como versão oficial interna. Leitura pública pode ser adicionada em fase futura.'),
              value: _publicado,
              onChanged: (v) => setState(() => _publicado = v),
            ),
          ] else ...[
            ListTile(
              title: const Text('Ativa'),
              subtitle: Text(_ativo ? 'Sim' : 'Não'),
            ),
            ListTile(
              title: const Text('Publicada'),
              subtitle: Text(_publicado ? 'Sim' : 'Não'),
            ),
          ],
          if (_salvando)
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }
}

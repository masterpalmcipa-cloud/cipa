import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/psico_ia_assistente.dart';
import '../../core/errors/app_exception.dart';
import '../../models/psico_mensagem.dart';
import '../../models/psico_sessao.dart';
import '../../providers/providers.dart';
import '../../widgets/common/chat_auto_scroll.dart';

bool _msgVisivelHumano(PsicoMensagem m) {
  switch (m.autor) {
    case PsicoMensagemAutor.sistema:
    case PsicoMensagemAutor.psicologa:
      return true;
    case PsicoMensagemAutor.ia:
      return false;
    case PsicoMensagemAutor.denunciante:
      return m.canal != PsicoMensagemCanal.ia;
  }
}

bool _msgVisivelIa(PsicoMensagem m) {
  switch (m.autor) {
    case PsicoMensagemAutor.ia:
      return true;
    case PsicoMensagemAutor.denunciante:
      return m.canal == PsicoMensagemCanal.ia;
    case PsicoMensagemAutor.psicologa:
    case PsicoMensagemAutor.sistema:
      return false;
  }
}

String _rotuloAutor(PsicoMensagem m) {
  switch (m.autor) {
    case PsicoMensagemAutor.denunciante:
      return 'Você';
    case PsicoMensagemAutor.psicologa:
      return 'Psicóloga(o)';
    case PsicoMensagemAutor.sistema:
      return 'Psicologia';
    case PsicoMensagemAutor.ia:
      return 'Apoio com IA';
  }
}

/// Chat público via callables (token de acesso — sem leitura direta no Firestore).
class PublicPsicoChatScreen extends ConsumerStatefulWidget {
  const PublicPsicoChatScreen({
    super.key,
    required this.slug,
    required this.sessionId,
    required this.accessToken,
  });

  final String slug;
  final String sessionId;
  final String accessToken;

  @override
  ConsumerState<PublicPsicoChatScreen> createState() => _PublicPsicoChatScreenState();
}

class _PublicPsicoChatScreenState extends ConsumerState<PublicPsicoChatScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  bool _enviando = false;
  bool _iaPensando = false;
  int _canalSegment = 0;
  int _lastFiltradoCount = 0;
  bool _forceScrollToBottom = false;

  PsicoSessaoStatus _status = PsicoSessaoStatus.aberta;
  List<PsicoMensagem> _mensagens = [];
  String? _erro;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    if (widget.accessToken.trim().isEmpty) {
      _erro = 'Acesso inválido. Volte e entre com protocolo e PIN.';
      return;
    }
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) => _atualizar());
    WidgetsBinding.instance.addPostFrameCallback((_) => _atualizar());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _atualizar() async {
    if (widget.accessToken.trim().isEmpty) return;
    try {
      final chat = ref.read(psicoChatVisitanteServiceProvider);
      final estado = await chat.obterEstado(
        sessionId: widget.sessionId,
        empresaSlug: widget.slug,
        accessToken: widget.accessToken,
      );
      final msgs = await chat.listarMensagens(
        sessionId: widget.sessionId,
        empresaSlug: widget.slug,
        accessToken: widget.accessToken,
      );
      if (!mounted) return;
      setState(() {
        _status = PsicoSessaoStatus.fromString(estado.status) ?? PsicoSessaoStatus.aberta;
        _mensagens = msgs;
        _erro = null;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _erro = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _erro = 'Falha ao atualizar a conversa.');
    }
  }

  Future<void> _enviar() async {
    if (_status == PsicoSessaoStatus.encerrada) return;
    final t = _ctrl.text.trim();
    if (t.isEmpty || _enviando || widget.accessToken.trim().isEmpty) return;

    final empresa = ref.read(empresaPorSlugPublicoProvider(widget.slug)).valueOrNull;
    final showIa = empresa?.psicoIaHabilitado == true;
    final canal = (showIa && _canalSegment == 1) ? PsicoMensagemCanal.ia : PsicoMensagemCanal.humano;

    setState(() => _enviando = true);
    try {
      final chat = ref.read(psicoChatVisitanteServiceProvider);
      await chat.enviarMensagem(
        sessionId: widget.sessionId,
        empresaSlug: widget.slug,
        accessToken: widget.accessToken,
        texto: t,
        canal: canal,
      );
      _ctrl.clear();
      if (mounted) setState(() => _forceScrollToBottom = true);
      await _atualizar();

      if (canal == PsicoMensagemCanal.ia && empresa?.psicoIaHabilitado == true) {
        setState(() => _iaPensando = true);
        try {
          await ref.read(psicoIaServiceProvider).solicitarResposta(
                sessionId: widget.sessionId,
                empresaSlug: widget.slug,
                textoUsuario: t,
                accessToken: widget.accessToken,
              );
          await _atualizar();
        } on AppException catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
          }
        } finally {
          if (mounted) {
            setState(() {
              _iaPensando = false;
              _forceScrollToBottom = true;
            });
          }
        }
      }
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível enviar a mensagem. Tente novamente.')),
        );
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  List<PsicoMensagem> _filtrar(List<PsicoMensagem> list, {required bool showIa, required int segment}) {
    if (showIa && segment == 1) {
      return list.where(_msgVisivelIa).toList();
    }
    return list.where(_msgVisivelHumano).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_erro != null && _erro!.contains('Acesso inválido')) {
      return Scaffold(
        appBar: AppBar(title: const Text('Apoio psicológico')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(_erro!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.go('/d/${widget.slug}/apoio-psico'),
                  child: const Text('Entrar com protocolo e PIN'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final empresaAsync = ref.watch(empresaPorSlugPublicoProvider(widget.slug));
    final empresa = empresaAsync.valueOrNull;
    final showIa = empresa?.psicoIaHabilitado == true;
    final encerrada = _status == PsicoSessaoStatus.encerrada;
    final filtrados = _filtrar(_mensagens, showIa: showIa, segment: _canalSegment);
    final n = filtrados.length;
    final shouldScroll = chatShouldScrollToBottom(
      scrollController: _scroll,
      previousCount: _lastFiltradoCount,
      newCount: n,
      force: _forceScrollToBottom,
    );
    if (shouldScroll) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
        _lastFiltradoCount = n;
        _forceScrollToBottom = false;
      });
    } else {
      _lastFiltradoCount = n;
      _forceScrollToBottom = false;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Apoio psicológico'),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.go('/d/${widget.slug}'),
        ),
      ),
      body: Column(
        children: [
          if (_erro != null)
            MaterialBanner(
              content: Text(_erro!),
              actions: [
                TextButton(onPressed: _atualizar, child: const Text('Tentar de novo')),
              ],
            ),
          if (encerrada)
            Container(
              width: double.infinity,
              color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.35),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                'Esta conversa foi encerrada. Você ainda pode ver o histórico abaixo.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          if (showIa && !encerrada) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment<int>(
                    value: 0,
                    label: Text('Psicóloga(o)'),
                    icon: Icon(Icons.person_outline),
                  ),
                  ButtonSegment<int>(
                    value: 1,
                    label: Text('Apoio com IA'),
                    icon: Icon(Icons.smart_toy_outlined),
                  ),
                ],
                selected: {_canalSegment},
                onSelectionChanged: (s) => setState(() {
                  _canalSegment = s.first;
                  _forceScrollToBottom = true;
                }),
              ),
            ),
            if (_canalSegment == 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  PsicoIaAssistente.avisoModoIa,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
          ],
          Expanded(
            child: filtrados.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        showIa && _canalSegment == 1
                            ? 'Nenhuma mensagem neste modo ainda. Escreva abaixo — o assistente responderá em instantes (se o serviço estiver configurado).'
                            : 'Nenhuma mensagem ainda. Escreva abaixo — a psicologia do canal verá no painel.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    itemCount: filtrados.length,
                    itemBuilder: (context, i) {
                      final m = filtrados[i];
                      final isEu = m.autor == PsicoMensagemAutor.denunciante;
                      return Align(
                        alignment: isEu ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.82),
                          decoration: BoxDecoration(
                            color: isEu
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Theme.of(context).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _rotuloAutor(m),
                                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  if (m.autor == PsicoMensagemAutor.sistema)
                                    Text(
                                      'Automático',
                                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                            color: Theme.of(context).colorScheme.outline,
                                          ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              SelectableText(m.texto),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (_iaPensando) const LinearProgressIndicator(minHeight: 2),
          if (!encerrada)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        minLines: 1,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          hintText: 'Sua mensagem…',
                          border: OutlineInputBorder(),
                        ),
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _enviar(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: (_enviando || _iaPensando) ? null : _enviar,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.all(16),
                        minimumSize: const Size(48, 48),
                      ),
                      child: _enviando
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

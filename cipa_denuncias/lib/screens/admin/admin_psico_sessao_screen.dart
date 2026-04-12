import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/psico_mensagem.dart';
import '../../models/psico_sessao.dart';
import '../../providers/providers.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/chat_auto_scroll.dart';

String _rotuloMensagemAdmin(PsicoMensagem m) {
  switch (m.autor) {
    case PsicoMensagemAutor.denunciante:
      return 'Visitante';
    case PsicoMensagemAutor.psicologa:
      return 'Psicóloga(o)';
    case PsicoMensagemAutor.sistema:
      return 'Psicologia (automático)';
    case PsicoMensagemAutor.ia:
      return 'Apoio com IA';
  }
}

bool _isLadoProfissionalOuFerramenta(PsicoMensagem m) {
  return m.autor == PsicoMensagemAutor.psicologa ||
      m.autor == PsicoMensagemAutor.sistema ||
      m.autor == PsicoMensagemAutor.ia;
}

/// Painel: visualizar e responder na sessão de apoio psicológico.
class AdminPsicoSessaoScreen extends ConsumerStatefulWidget {
  const AdminPsicoSessaoScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<AdminPsicoSessaoScreen> createState() => _AdminPsicoSessaoScreenState();
}

class _AdminPsicoSessaoScreenState extends ConsumerState<AdminPsicoSessaoScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  bool _enviando = false;
  int _lastMsgCount = 0;
  bool _forceScrollToBottom = false;

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _enviar(PsicoSessao sessao) async {
    if (sessao.status == PsicoSessaoStatus.encerrada) return;
    final t = _ctrl.text.trim();
    if (t.isEmpty || _enviando) return;
    setState(() => _enviando = true);
    try {
      await ref.read(psicoSessaoRepositoryProvider).enviarMensagemPsicologa(sessao.id, t);
      _ctrl.clear();
      if (mounted) setState(() => _forceScrollToBottom = true);
    } catch (e, st) {
      debugPrint('AdminPsicoSessaoScreen._enviar: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível enviar a mensagem. Tente novamente.')),
        );
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _encerrar(PsicoSessao sessao) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Encerrar conversa'),
        content: const Text('O visitante não poderá enviar novas mensagens. Continuar?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Encerrar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(psicoSessaoRepositoryProvider).atualizarStatus(sessao.id, PsicoSessaoStatus.encerrada);
    } catch (e, st) {
      debugPrint('AdminPsicoSessaoScreen._encerrar: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível encerrar a conversa. Tente novamente.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(psicoSessaoRepositoryProvider);
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;

    return StreamBuilder<PsicoSessao?>(
      stream: repo.streamSessao(widget.sessionId),
      builder: (context, snap) {
        final sessao = snap.data;
        if (snap.connectionState == ConnectionState.waiting && sessao == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Sessão')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        if (sessao == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Sessão')),
            body: const Center(child: Text('Sessão não encontrada.')),
          );
        }

        if (usuario != null && !usuario.podeGerenciarEmpresa(sessao.empresaId)) {
          return Scaffold(
            appBar: AppBar(title: const Text('Sessão')),
            body: const Center(child: Text('Sem permissão para esta sessão.')),
          );
        }

        final encerrada = sessao.status == PsicoSessaoStatus.encerrada;

        return Scaffold(
          appBar: AppBar(
            title: Text('Apoio · ${sessao.empresaSlug}'),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => context.go('/admin/apoio-psico'),
            ),
            actions: [
              if (!encerrada)
                TextButton(
                  onPressed: () => _encerrar(sessao),
                  child: const Text('Encerrar'),
                ),
            ],
          ),
          drawer: AdminDrawer(usuario: usuario),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Wrap(
                  spacing: 8,
                  children: [
                    Chip(label: Text(sessao.status.labelPt)),
                    Chip(
                      label: Text('ID: ${sessao.id.length > 20 ? '${sessao.id.substring(0, 16)}…' : sessao.id}'),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
              if (encerrada)
                Container(
                  width: double.infinity,
                  color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.35),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: const Text('Conversa encerrada — apenas leitura.'),
                ),
              Expanded(
                child: StreamBuilder<List<PsicoMensagem>>(
                  stream: repo.streamMensagens(sessao.id),
                  builder: (context, msgSnap) {
                    final list = msgSnap.data ?? [];
                    final n = list.length;
                    final shouldScroll = chatShouldScrollToBottom(
                      scrollController: _scroll,
                      previousCount: _lastMsgCount,
                      newCount: n,
                      force: _forceScrollToBottom,
                    );
                    if (shouldScroll) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted || !_scroll.hasClients) return;
                        _scroll.jumpTo(_scroll.position.maxScrollExtent);
                        _lastMsgCount = n;
                        _forceScrollToBottom = false;
                      });
                    } else {
                      _lastMsgCount = n;
                      _forceScrollToBottom = false;
                    }
                    if (list.isEmpty) {
                      return const Center(child: Text('Sem mensagens ainda.'));
                    }
                    return ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final m = list[i];
                        final ladoEquipe = _isLadoProfissionalOuFerramenta(m);
                        return Align(
                          alignment: ladoEquipe ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.82),
                            decoration: BoxDecoration(
                              color: ladoEquipe
                                  ? Theme.of(context).colorScheme.primaryContainer
                                  : Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _rotuloMensagemAdmin(m),
                                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                SelectableText(m.texto),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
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
                              hintText: 'Resposta da psicologia…',
                              border: OutlineInputBorder(),
                            ),
                            onSubmitted: (_) => _enviar(sessao),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: _enviando ? null : () => _enviar(sessao),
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
      },
    );
  }
}

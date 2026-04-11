import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../models/empresa.dart';
import '../../models/psico_sucesso_extra.dart';
import '../../providers/providers.dart';
import '../../widgets/common/error_display.dart';
import '../../widgets/common/loading_view.dart';

/// Entrada do apoio psicológico anônimo: cria [psico_sessoes] ou retorna à sessão por protocolo + PIN.
class PublicPsicoEntradaScreen extends ConsumerStatefulWidget {
  const PublicPsicoEntradaScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<PublicPsicoEntradaScreen> createState() => _PublicPsicoEntradaScreenState();
}

class _PublicPsicoEntradaScreenState extends ConsumerState<PublicPsicoEntradaScreen> {
  bool _criando = false;
  bool _retornando = false;

  final _protocoloCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();

  @override
  void dispose() {
    _protocoloCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _iniciar(Empresa empresa) async {
    if (_criando) return;
    setState(() => _criando = true);
    try {
      final result = await ref.read(psicoSessaoRepositoryProvider).criarSessao(empresa: empresa);
      if (!mounted) return;
      context.go(
        '/d/${widget.slug}/apoio-psico/sucesso',
        extra: PsicoSucessoExtra(
          sessionId: result.sessionId,
          protocolo: result.protocolo,
          pinAcompanhamento: result.pinAcompanhamento,
        ),
      );
    } on Exception catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Não foi possível abrir a sessão: $e')));
      }
    } finally {
      if (mounted) setState(() => _criando = false);
    }
  }

  Future<void> _continuarConversa() async {
    if (_retornando) return;
    setState(() => _retornando = true);
    try {
      final id = await ref.read(psicoRetornoServiceProvider).validarRetorno(
            empresaSlug: widget.slug,
            protocolo: _protocoloCtrl.text,
            pin: _pinCtrl.text,
          );
      if (!mounted) return;
      context.go('/d/${widget.slug}/apoio-psico/chat/$id');
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _retornando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.slug.trim().isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Apoio psicológico')),
        body: const Center(child: Text('Link inválido.')),
      );
    }

    final async = ref.watch(empresaPorSlugPublicoProvider(widget.slug));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Apoio psicológico anônimo'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.go('/d/${widget.slug}'),
        ),
      ),
      body: async.when(
        data: (empresa) {
          if (empresa == null || !empresa.ativo) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Empresa não encontrada ou canal inativo.'),
              ),
            );
          }
          final scheme = Theme.of(context).colorScheme;
          return SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(Icons.psychology_outlined, size: 64, color: scheme.primary),
                      const SizedBox(height: 20),
                      Text(
                        empresa.nome,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Este é um espaço anônimo de escuta. Você não precisa de login. '
                        'Ao iniciar, você recebe um protocolo e um PIN para voltar a esta conversa quando quiser.',
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.45,
                            ),
                      ),
                      const SizedBox(height: 28),
                      FilledButton(
                        onPressed: _criando ? null : () => _iniciar(empresa),
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                        child: _criando
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Iniciar conversa anônima'),
                      ),
                      const SizedBox(height: 40),
                      Text(
                        'Continuar uma conversa',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Informe o protocolo e o PIN que você guardou para retomar o mesmo atendimento.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.4,
                            ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _protocoloCtrl,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'Protocolo',
                          hintText: 'Ex.: PSICO-20260401-ABC12',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _pinCtrl,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _continuarConversa(),
                        decoration: const InputDecoration(
                          labelText: 'PIN',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.tonal(
                        onPressed: (_criando || _retornando) ? null : _continuarConversa,
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                        child: _retornando
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Entrar na conversa'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
        loading: () => const LoadingView(message: 'Carregando…'),
        error: (e, _) => ErrorDisplay(
          message: 'Erro ao carregar.\n$e',
          onRetry: () => ref.invalidate(empresaPorSlugPublicoProvider(widget.slug)),
        ),
      ),
    );
  }
}

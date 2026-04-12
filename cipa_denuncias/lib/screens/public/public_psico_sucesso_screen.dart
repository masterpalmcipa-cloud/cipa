import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// Após criar sessão: exibe protocolo e PIN para retorno anônimo à conversa.
class PublicPsicoSucessoScreen extends StatelessWidget {
  const PublicPsicoSucessoScreen({
    super.key,
    required this.slug,
    required this.sessionId,
    required this.protocolo,
    required this.pinAcompanhamento,
  });

  final String slug;
  final String sessionId;
  final String protocolo;
  final String pinAcompanhamento;

  bool get _slugOk => slug.trim().isNotEmpty;

  /// Fluxo completo via [extra]; acesso direto à URL costuma vir sem estes campos.
  bool get _dadosDaSessaoPresentes =>
      sessionId.trim().isNotEmpty && protocolo.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (!_slugOk) {
      return Scaffold(
        backgroundColor: scheme.surface,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.link_off_outlined, size: 56, color: scheme.primary),
                    const SizedBox(height: 16),
                    Text(
                      'Link incompleto',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Abra o apoio psicológico a partir do canal da empresa (QR Code ou link oficial).',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: () => context.go('/'),
                      child: const Text('Ir ao início'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (!_dadosDaSessaoPresentes) {
      return Scaffold(
        backgroundColor: scheme.surface,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.psychology_outlined, size: 56, color: scheme.primary),
                    const SizedBox(height: 20),
                    Text(
                      'Dados da sessão indisponíveis aqui',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Esta página só mostra protocolo e PIN logo após iniciar uma sessão. '
                      'Se você atualizou o navegador ou abriu o endereço direto, use a entrada do apoio '
                      'para iniciar de novo ou informar protocolo e PIN salvos.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                    ),
                    const SizedBox(height: 28),
                    FilledButton.icon(
                      onPressed: () => context.go('/d/${slug.trim()}/apoio-psico'),
                      icon: const Icon(Icons.psychology_outlined),
                      label: const Text('Abrir apoio psicológico'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => context.go('/d/${slug.trim()}'),
                      child: const Text('Voltar ao canal de denúncias'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final pinOk = pinAcompanhamento.isNotEmpty;

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),
                  Icon(Icons.psychology_outlined, size: 64, color: scheme.primary),
                  const SizedBox(height: 24),
                  Text(
                    'Sessão iniciada',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Guarde o protocolo e o PIN para voltar a esta conversa em outro momento ou aparelho, '
                    'sem login e sem identificar-se.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Protocolo',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                      child: SelectableText(
                        protocolo.isEmpty ? '—' : protocolo,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              letterSpacing: 0.5,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: protocolo.isEmpty
                        ? null
                        : () async {
                            await Clipboard.setData(ClipboardData(text: protocolo));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Protocolo copiado')),
                              );
                            }
                          },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copiar protocolo'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  ),
                  if (pinOk) ...[
                    const SizedBox(height: 28),
                    Text(
                      'PIN da sessão',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                        child: SelectableText(
                          pinAcompanhamento,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                letterSpacing: 2,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: pinAcompanhamento));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('PIN copiado')),
                          );
                        }
                      },
                      icon: const Icon(Icons.pin_outlined),
                      label: const Text('Copiar PIN'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    ),
                  ],
                  const SizedBox(height: 28),
                  FilledButton.icon(
                    onPressed: () => context.go('/d/$slug/apoio-psico/chat/$sessionId'),
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: const Text('Ir para a conversa'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => context.go('/d/$slug'),
                    child: const Text('Voltar ao canal de denúncias'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

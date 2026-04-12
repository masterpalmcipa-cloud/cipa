import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

class PublicDenunciaSuccessScreen extends StatelessWidget {
  const PublicDenunciaSuccessScreen({
    super.key,
    required this.protocolo,
    required this.pinAcompanhamento,
  });

  final String protocolo;
  /// Vazio se o usuário abriu a página só com ?p= (ex.: após recarregar).
  final String pinAcompanhamento;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
                  const SizedBox(height: 24),
                  Icon(
                    Icons.verified_outlined,
                    size: 72,
                    color: scheme.primary,
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Denúncia registrada',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Guarde o protocolo e o PIN em local privado. Eles permitem acompanhar o andamento '
                    'sem login, sem expor outros dados e sem revelar a denúncia a terceiros que não devam ver o caso.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                  ),
                  const SizedBox(height: 36),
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
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                      child: SelectableText(
                        protocolo.isEmpty ? '—' : protocolo,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              letterSpacing: 1.1,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.tonalIcon(
                    onPressed: protocolo.isEmpty
                        ? null
                        : () async {
                            await Clipboard.setData(ClipboardData(text: protocolo));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Protocolo copiado para a área de transferência')),
                              );
                            }
                          },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copiar protocolo'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                  const SizedBox(height: 32),
                  if (pinOk) ...[
                    Text(
                      'PIN de acompanhamento',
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
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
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
                    const SizedBox(height: 20),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: pinAcompanhamento));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('PIN copiado para a área de transferência')),
                          );
                        }
                      },
                      icon: const Icon(Icons.pin_outlined),
                      label: const Text('Copiar PIN'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ] else
                    Text(
                      'O PIN não está disponível nesta página (por exemplo, após recarregar). '
                      'Se você não anotou o PIN no envio, use apenas o protocolo e contate o suporte da empresa.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  const SizedBox(height: 28),
                  FilledButton.icon(
                    onPressed: () {
                      final q = protocolo.isEmpty ? '' : '?p=${Uri.encodeComponent(protocolo)}';
                      context.push('/acompanhar$q');
                    },
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('Acompanhar andamento'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () => context.go('/'),
                    child: const Text('Voltar ao início'),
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/date_utils.dart';
import '../../providers/providers.dart';
import '../../widgets/common/error_display.dart';
import '../../widgets/common/loading_view.dart';

/// Leitura pública de uma política — `/d/:slug/politicas/:politicaId`.
class PublicPoliticaDetailScreen extends ConsumerWidget {
  const PublicPoliticaDetailScreen({super.key, required this.slug, required this.politicaId});

  final String slug;
  final String politicaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = slug.trim();
    final id = politicaId.trim();
    if (s.isEmpty || id.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Política')),
        body: const Center(child: Text('Link inválido.')),
      );
    }

    final async = ref.watch(politicaPublicaDetalheProvider((slug: s, politicaId: id)));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Política'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.go('/d/$s/politicas'),
        ),
      ),
      body: async.when(
        loading: () => const LoadingView(message: 'Carregando…'),
        error: (e, _) => ErrorDisplay(message: 'Não foi possível abrir: $e'),
        data: (p) {
          if (p == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Esta política não está disponível para leitura pública ou não existe.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            );
          }
          final scheme = Theme.of(context).colorScheme;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  p.titulo.isNotEmpty ? p.titulo : 'Política',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Chip(label: Text(p.tipo.labelPt), visualDensity: VisualDensity.compact),
                    Chip(
                      label: Text('v${p.versao}'),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                    Chip(
                      label: const Text('Publicada'),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: scheme.primaryContainer.withValues(alpha: 0.6),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (p.dataPublicacao != null)
                  Text(
                    'Publicação: ${formatDateTimePt(p.dataPublicacao)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                if (p.updatedAt != null)
                  Text(
                    'Última atualização: ${formatDateTimePt(p.updatedAt)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                if (p.resumo != null && p.resumo!.trim().isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    p.resumo!.trim(),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontStyle: FontStyle.italic,
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
                const SizedBox(height: 20),
                Divider(color: scheme.outlineVariant),
                const SizedBox(height: 12),
                SelectableText(
                  p.conteudo,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.45),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

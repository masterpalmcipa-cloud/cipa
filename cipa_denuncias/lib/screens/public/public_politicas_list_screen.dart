import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/date_utils.dart';
import '../../models/politica_compliance.dart';
import '../../providers/providers.dart';
import '../../widgets/common/error_display.dart';
import '../../widgets/common/loading_view.dart';

/// Lista pública de políticas de compliance publicadas — `/d/:slug/politicas`.
class PublicPoliticasListScreen extends ConsumerWidget {
  const PublicPoliticasListScreen({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = slug.trim();
    if (s.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Políticas')),
        body: const Center(child: Text('Link inválido.')),
      );
    }

    final empAsync = ref.watch(empresaPorSlugPublicoProvider(s));
    final listAsync = ref.watch(politicasPublicasPorSlugProvider(s));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Políticas publicadas'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.go('/d/$s'),
        ),
      ),
      body: empAsync.when(
        loading: () => const LoadingView(message: 'Carregando…'),
        error: (e, _) => ErrorDisplay(message: 'Não foi possível carregar: $e'),
        data: (empresa) {
          if (empresa == null || !empresa.ativo) {
            return const Center(child: Text('Canal não disponível ou empresa inativa.'));
          }
          return listAsync.when(
            loading: () => const LoadingView(message: 'Carregando políticas…'),
            error: (e, _) => ErrorDisplay(message: 'Não foi possível listar políticas: $e'),
            data: (list) => _body(context, empresa.nomeExibicaoPublico.trim().isNotEmpty ? empresa.nomeExibicaoPublico : empresa.nome, list),
          );
        },
      ),
    );
  }

  Widget _body(BuildContext context, String nomeEmpresa, List<PoliticaCompliance> list) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          nomeEmpresa,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Text(
          'Documentos internos disponibilizados para leitura. Rascunhos e documentos inativos não aparecem aqui.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
        ),
        const SizedBox(height: 20),
        if (list.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Nenhuma política publicada no momento.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
          )
        else
          ...list.map(
            (p) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text(p.titulo.isNotEmpty ? p.titulo : '(Sem título)', maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '${p.tipo.labelPt} · versão ${p.versao}'
                  '${p.updatedAt != null ? ' · atualizada em ${formatDateTimePt(p.updatedAt)}' : ''}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/d/${slug.trim()}/politicas/${p.id}'),
              ),
            ),
          ),
      ],
    );
  }
}

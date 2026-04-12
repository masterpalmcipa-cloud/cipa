import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/empresa.dart';
import '../../providers/providers.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/loading_view.dart';
import '../../widgets/common/user_facing_async_error.dart';
import '../../widgets/common/web_safe_network_image.dart';

final _empresasAdminProvider = StreamProvider.autoDispose<List<Empresa>>((ref) {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  if (u == null || !u.ativo) return Stream.value([]);
  return ref.read(empresaRepositoryProvider).streamForAdmin(u.empresaId);
});

class AdminEmpresasScreen extends ConsumerWidget {
  const AdminEmpresasScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_empresasAdminProvider);
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;

    if (usuario != null && !usuario.podeAdministrarTenant) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Empresas'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/admin/dashboard'),
          ),
        ),
        drawer: AdminDrawer(usuario: usuario),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Apenas perfil administrador pode gerenciar o cadastro da empresa. '
              'Seu usuário está como leitura ou operação (sem configuração de tenant).',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Empresas'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/dashboard'),
        ),
      ),
      drawer: AdminDrawer(usuario: usuario),
      floatingActionButton: usuario != null && usuario.empresaId.isEmpty
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/admin/empresas/nova'),
              icon: const Icon(Icons.add),
              label: const Text('Nova empresa'),
            )
          : null,
      body: async.when(
        data: (list) {
          if (list.isEmpty) {
            return const Center(child: Text('Nenhuma empresa vinculada ao seu usuário.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            itemBuilder: (context, i) {
              final e = list[i];
              return Card(
                child: ListTile(
                  leading: e.logoUrl != null && e.logoUrl!.isNotEmpty
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: WebSafeNetworkImage(
                            imageUrl: e.logoUrl!,
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                          ),
                        )
                      : const Icon(Icons.business),
                  title: Text(e.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${e.slug} · ${e.ativo ? "Ativa" : "Inativa"}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/admin/empresas/${e.id}/editar'),
                ),
              );
            },
          );
        },
        loading: () => const LoadingView(),
        error: (e, _) => UserFacingAsyncError(
          error: e,
          title: 'Empresas',
          onRetry: () => ref.invalidate(_empresasAdminProvider),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/masterpalm_dono.dart';
import '../../models/usuario_admin.dart';
import '../../providers/providers.dart';
import 'app_brand_logo.dart';

/// Menu lateral padrão do painel administrativo.
class AdminDrawer extends ConsumerWidget {
  const AdminDrawer({super.key, this.usuario});

  final UsuarioAdmin? usuario;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authEmail = ref.watch(firebaseAuthProvider).currentUser?.email;
    final mostrarPainelDono = usuario != null &&
        (usuario!.isDonoApp || MasterpalmDono.matchesEmail(authEmail));
    final email = usuario?.email ?? '';

    return Drawer(
      child: ListView(
        children: [
          UserAccountsDrawerHeader(
            accountName: const Text('Administrador'),
            accountEmail: Text(email.isEmpty ? '—' : email),
            currentAccountPicture: CircleAvatar(
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: ClipOval(
                child: AppBrandLogo(height: 40, width: 40, fit: BoxFit.cover),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.dashboard_outlined),
            title: const Text('Dashboard'),
            onTap: () {
              Navigator.pop(context);
              context.go('/admin/dashboard');
            },
          ),
          ListTile(
            leading: const Icon(Icons.assessment_outlined),
            title: const Text('Relatório consolidado'),
            subtitle: const Text('Visão executiva por período'),
            onTap: () {
              Navigator.pop(context);
              context.go('/admin/relatorio-consolidado');
            },
          ),
          ListTile(
            leading: const Icon(Icons.list_alt),
            title: const Text('Denúncias'),
            onTap: () {
              Navigator.pop(context);
              context.go('/admin/denuncias');
            },
          ),
          ListTile(
            leading: const Icon(Icons.psychology_outlined),
            title: const Text('Apoio psicológico'),
            onTap: () {
              Navigator.pop(context);
              context.go('/admin/apoio-psico');
            },
          ),
          if (usuario != null && usuario!.podeAdministrarTenant) ...[
            ListTile(
              leading: const Icon(Icons.business),
              title: const Text('Empresas'),
              onTap: () {
                Navigator.pop(context);
                context.go('/admin/empresas');
              },
            ),
            ListTile(
              leading: Icon(Icons.workspace_premium_outlined, color: Theme.of(context).colorScheme.tertiary),
              title: const Text('Assinatura MasterPalm'),
              subtitle: const Text('Planos, cobrança SaaS e unidades'),
              onTap: () {
                Navigator.pop(context);
                context.go('/admin/assinatura');
              },
            ),
          ],
          ListTile(
            leading: const Icon(Icons.qr_code_2_outlined),
            title: const Text('Configuração / QR Code'),
            onTap: () {
              Navigator.pop(context);
              context.go('/admin/configuracao');
            },
          ),
          ListTile(
            leading: const Icon(Icons.policy_outlined),
            title: const Text('Políticas de compliance'),
            subtitle: const Text('Código de conduta e documentos internos'),
            onTap: () {
              Navigator.pop(context);
              context.go('/admin/politicas-compliance');
            },
          ),
          if (mostrarPainelDono) ...[
            const Divider(),
            ListTile(
              leading: Icon(Icons.language_outlined, color: Theme.of(context).colorScheme.primary),
              title: const Text('Site público (landing)'),
              subtitle: const Text('Textos, imagem de capa e contatos'),
              onTap: () {
                Navigator.pop(context);
                context.go('/admin/marketing-site');
              },
            ),
            ListTile(
              leading: Icon(Icons.admin_panel_settings, color: Theme.of(context).colorScheme.primary),
              title: const Text('Administração MasterPalm'),
              subtitle: const Text('Usuários e configuração global'),
              onTap: () {
                Navigator.pop(context);
                context.go('/admin/master');
              },
            ),
          ],
        ],
      ),
    );
  }
}

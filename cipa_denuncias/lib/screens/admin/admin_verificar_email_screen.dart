import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/providers.dart';
import '../../widgets/common/app_brand_logo.dart';

/// Bloqueia o painel até o e-mail ser verificado (link do Firebase Auth).
class AdminVerificarEmailScreen extends ConsumerStatefulWidget {
  const AdminVerificarEmailScreen({super.key});

  @override
  ConsumerState<AdminVerificarEmailScreen> createState() => _AdminVerificarEmailScreenState();
}

class _AdminVerificarEmailScreenState extends ConsumerState<AdminVerificarEmailScreen> {
  bool _loading = false;
  bool _enviando = false;

  Future<void> _recarregarESair() async {
    setState(() => _loading = true);
    try {
      await ref.read(authRepositoryProvider).reloadCurrentUser();
      if (!mounted) return;
      final u = FirebaseAuth.instance.currentUser;
      if (u != null && u.emailVerified) {
        context.go('/admin/dashboard');
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ainda não detectamos a verificação. Abra o link do e-mail e tente de novo.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reenviar() async {
    setState(() => _enviando = true);
    try {
      await ref.read(authRepositoryProvider).sendEmailVerification();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enviamos outro e-mail. Verifique também a caixa de spam.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Não foi possível reenviar: $e')));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(firebaseAuthProvider).currentUser?.email ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Confirmar e-mail'),
        actions: [
          TextButton(
            onPressed: _loading
                ? null
                : () async {
                    await ref.read(authRepositoryProvider).signOut();
                    if (context.mounted) context.go('/admin/login');
                  },
            child: const Text('Sair'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppBrandLogo(height: 80, borderRadius: BorderRadius.circular(14)),
                  const SizedBox(height: 12),
                  Icon(Icons.mark_email_unread_outlined, size: 40, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 16),
                  Text(
                    'Verifique seu e-mail',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Para proteger sua conta e o acesso ao painel, confirme o endereço enviado pelo Firebase '
                    'para ${email.isEmpty ? 'seu e-mail' : email}.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 28),
                  FilledButton.icon(
                    onPressed: _loading ? null : _recarregarESair,
                    icon: _loading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_circle_outline),
                    label: Text(_loading ? 'Verificando…' : 'Já confirmei — continuar'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _enviando ? null : _reenviar,
                    icon: _enviando
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_outlined),
                    label: Text(_enviando ? 'Enviando…' : 'Reenviar e-mail'),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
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

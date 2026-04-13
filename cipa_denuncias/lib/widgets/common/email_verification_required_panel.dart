import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Quando as regras do Firestore exigem e-mail verificado e o utilizador ainda não confirmou.
class EmailVerificationRequiredPanel extends StatelessWidget {
  const EmailVerificationRequiredPanel({
    super.key,
    required this.onRefreshed,
  });

  final VoidCallback onRefreshed;

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email ?? 'seu e-mail';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.mark_email_unread_outlined, size: 48, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              'Confirme o e-mail',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'As regras de segurança só liberam os dados do painel depois da verificação. '
              'Abra o link enviado para $email.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => context.go('/admin/verificar-email'),
              child: const Text('Ir para verificação de e-mail'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () async {
                await user?.reload();
                onRefreshed();
              },
              child: const Text('Já confirmei — atualizar'),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Erro de stream/Future para UI: mensagem fixa em produção; detalhe técnico só em debug.
class UserFacingAsyncError extends StatelessWidget {
  const UserFacingAsyncError({
    super.key,
    required this.error,
    this.title = 'Algo deu errado',
    this.message = 'Não foi possível carregar os dados. Tente novamente em instantes.',
    this.onRetry,
  });

  final Object error;
  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (kDebugMode) {
      debugPrint('UserFacingAsyncError: $error');
    }
    final extra = kDebugMode ? '\n\n(${error.toString()})' : '';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 40, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              '$message$extra',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('Tentar novamente')),
            ],
          ],
        ),
      ),
    );
  }
}

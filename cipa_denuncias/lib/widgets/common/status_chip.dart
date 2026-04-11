import 'package:flutter/material.dart';

import '../../models/enums.dart';

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final StatusDenuncia status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Color bg;
    Color fg = scheme.onSurface;
    switch (status) {
      case StatusDenuncia.recebida:
        bg = scheme.primaryContainer;
        fg = scheme.onPrimaryContainer;
        break;
      case StatusDenuncia.emAnalise:
        bg = scheme.secondaryContainer;
        fg = scheme.onSecondaryContainer;
        break;
      case StatusDenuncia.resolvida:
        bg = Colors.green.shade100;
        fg = Colors.green.shade900;
        break;
      case StatusDenuncia.arquivada:
        bg = scheme.surfaceContainerHighest;
        fg = scheme.onSurfaceVariant;
        break;
    }
    return Chip(
      label: Text(status.labelPt),
      backgroundColor: bg,
      labelStyle: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 12),
      padding: const EdgeInsets.symmetric(horizontal: 4),
    );
  }
}

import 'package:flutter/material.dart';

import '../../models/enums.dart';

class PriorityBadge extends StatelessWidget {
  const PriorityBadge({super.key, required this.prioridade});

  final PrioridadeDenuncia prioridade;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Color c;
    switch (prioridade) {
      case PrioridadeDenuncia.baixa:
        c = scheme.outline;
        break;
      case PrioridadeDenuncia.media:
        c = scheme.tertiary;
        break;
      case PrioridadeDenuncia.alta:
        c = scheme.error;
        break;
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.flag, size: 16, color: c),
        const SizedBox(width: 4),
        Text(
          prioridade.labelPt,
          style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 12),
        ),
      ],
    );
  }
}

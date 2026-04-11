import 'package:flutter/material.dart';

import '../../core/utils/sla_denuncia_helper.dart';

class SlaBucketChip extends StatelessWidget {
  const SlaBucketChip({super.key, required this.bucket});

  final SlaBucketVisual bucket;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    late final Color bg;
    late final Color fg;
    late final IconData icon;
    switch (bucket) {
      case SlaBucketVisual.recente:
        bg = scheme.primaryContainer;
        fg = scheme.onPrimaryContainer;
        icon = Icons.schedule_outlined;
      case SlaBucketVisual.atencao:
        bg = scheme.secondaryContainer;
        fg = scheme.onSecondaryContainer;
        icon = Icons.warning_amber_outlined;
      case SlaBucketVisual.atrasada:
        bg = scheme.errorContainer;
        fg = scheme.onErrorContainer;
        icon = Icons.error_outline;
    }
    return Chip(
      avatar: Icon(icon, size: 18, color: fg),
      label: Text(bucket.labelPt),
      backgroundColor: bg,
      labelStyle: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 12),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/usuario_admin.dart';
import '../../providers/providers.dart';
import '../../services/admin_push_messaging_service.dart';

/// Inicializa FCM para administradores (Android/iOS): tópico por empresa + navegação ao tocar.
class AdminFcmBootstrap extends ConsumerStatefulWidget {
  const AdminFcmBootstrap({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AdminFcmBootstrap> createState() => _AdminFcmBootstrapState();
}

class _AdminFcmBootstrapState extends ConsumerState<AdminFcmBootstrap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await AdminPushMessagingService.instance.attachHandlersIfNeeded(ref);
      final async = ref.read(currentUsuarioAdminProvider);
      await AdminPushMessagingService.instance.syncTopicForUsuario(async.valueOrNull);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<UsuarioAdmin?>>(currentUsuarioAdminProvider, (prev, next) async {
      final u = next.valueOrNull;
      if (u == null) {
        await AdminPushMessagingService.instance.clearTopicOnLogout();
      } else {
        await AdminPushMessagingService.instance.syncTopicForUsuario(u);
      }
    });
    return widget.child;
  }
}

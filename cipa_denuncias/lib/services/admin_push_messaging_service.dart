import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/router/app_router.dart';
import '../core/utils/fcm_tenant_topic.dart';
import '../models/usuario_admin.dart';

/// Registra handlers FCM e sincroniza inscrição no tópico do tenant (`cipa_e_{empresaId}`).
class AdminPushMessagingService {
  AdminPushMessagingService._();
  static final AdminPushMessagingService instance = AdminPushMessagingService._();

  String? _subscribedTopic;
  bool _handlersAttached = false;

  Future<void> attachHandlersIfNeeded(WidgetRef ref) async {
    if (kIsWeb) return;
    if (_handlersAttached) return;
    _handlersAttached = true;

    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final ctx = rootNavigatorKey.currentContext;
      if (ctx == null) return;
      final n = message.notification;
      final title = n?.title ?? 'MasterPalm CIPA';
      final body = n?.body ?? '';
      // Context vem do navigator raiz (MaterialApp); callback FCM é síncrono.
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
        SnackBar(
          content: Text(body.isEmpty ? title : '$title\n$body'),
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'Abrir',
            onPressed: () => _navigateFromData(ref, message.data),
          ),
        ),
      );
    });

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      _navigateFromData(ref, message.data);
    });

    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navigateFromData(ref, initial.data);
      });
    }
  }

  void _navigateFromData(WidgetRef ref, Map<String, dynamic> data) {
    final kind = data['kind']?.toString();
    final router = ref.read(goRouterProvider);
    if (kind == 'denuncia') {
      final id = data['denunciaId']?.toString();
      if (id != null && id.isNotEmpty) {
        router.go('/admin/denuncias/$id');
        return;
      }
    }
    if (kind == 'psico_sessao' || kind == 'psico_msg') {
      final sid = data['sessionId']?.toString();
      if (sid != null && sid.isNotEmpty) {
        router.go('/admin/apoio-psico/$sid');
        return;
      }
    }
    router.go('/admin/dashboard');
  }

  /// Atualiza tópico conforme perfil admin (só usuários com [UsuarioAdmin.empresaId] recebem alertas do tenant).
  Future<void> syncTopicForUsuario(UsuarioAdmin? usuario) async {
    if (kIsWeb) return;
    final messaging = FirebaseMessaging.instance;

    await messaging.setAutoInitEnabled(true);

    if (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS) {
      await messaging.requestPermission(alert: true, badge: true, sound: true);
    } else {
      await messaging.requestPermission();
    }

    final nextTopic = (usuario != null && usuario.ativo && usuario.empresaId.isNotEmpty)
        ? fcmTenantTopicForEmpresa(usuario.empresaId)
        : null;

    if (_subscribedTopic != null && _subscribedTopic != nextTopic) {
      try {
        await messaging.unsubscribeFromTopic(_subscribedTopic!);
      } catch (_) {}
      _subscribedTopic = null;
    }

    if (nextTopic != null && nextTopic.isNotEmpty) {
      try {
        await messaging.subscribeToTopic(nextTopic);
        _subscribedTopic = nextTopic;
      } catch (_) {}
    }
  }

  Future<void> clearTopicOnLogout() async {
    if (kIsWeb) return;
    if (_subscribedTopic == null) return;
    try {
      await FirebaseMessaging.instance.unsubscribeFromTopic(_subscribedTopic!);
    } catch (_) {}
    _subscribedTopic = null;
  }
}

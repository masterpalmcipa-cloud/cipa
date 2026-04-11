import 'package:cloud_functions/cloud_functions.dart';

import '../core/errors/app_exception.dart';

/// Chama a HTTPS Callable `reenviarNotificacaoDenuncia` (backend). Token WhatsApp só no servidor.
class DenunciaNotificationService {
  DenunciaNotificationService(this._functions);

  final FirebaseFunctions _functions;

  /// Reenvia o alerta WhatsApp para a denúncia. [force] ignora idempotência no backend.
  Future<void> reenviarAlertaWhatsapp({
    required String denunciaId,
    bool force = false,
  }) async {
    final callable = _functions.httpsCallable('reenviarNotificacaoDenuncia');
    try {
      final result = await callable.call(<String, dynamic>{
        'denunciaId': denunciaId,
        'force': force,
      });
      final data = result.data;
      if (data is! Map || data['ok'] != true) {
        throw const AppException('Resposta inesperada do servidor.');
      }
    } on FirebaseFunctionsException catch (e) {
      throw AppException(_msgReenviar(e));
    }
  }

  /// Reenvia o e-mail de alerta da denúncia (SMTP nas Cloud Functions). [force] ignora idempotência por log.
  Future<void> reenviarAlertaEmail({
    required String denunciaId,
    bool force = false,
  }) async {
    final callable = _functions.httpsCallable('reenviarEmailDenuncia');
    try {
      final result = await callable.call(<String, dynamic>{
        'denunciaId': denunciaId,
        'force': force,
      });
      final data = result.data;
      if (data is! Map || data['ok'] != true) {
        throw const AppException('Resposta inesperada do servidor.');
      }
    } on FirebaseFunctionsException catch (e) {
      throw AppException(_msgReenviar(e));
    }
  }

  String _msgReenviar(FirebaseFunctionsException e) {
    final m = e.message?.trim();
    if (m != null && m.isNotEmpty) return m;
    switch (e.code) {
      case 'unauthenticated':
        return 'Sessão expirada. Entre de novo no painel.';
      case 'permission-denied':
        return 'Sem permissão para reenviar este alerta.';
      case 'not-found':
        return 'Denúncia não encontrada.';
      case 'failed-precondition':
        return 'Dados incompletos na denúncia.';
      case 'internal':
        return 'Falha no servidor. Para WhatsApp: confira em Configurações o token da empresa; se não houver, os segredos WHATSAPP_* nas Cloud Functions. Para e-mail: SMTP nas functions.';
      default:
        return 'Falha ao reenviar alerta (${e.code}).';
    }
  }
}

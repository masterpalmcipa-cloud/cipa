import 'package:cloud_functions/cloud_functions.dart';

import '../core/errors/app_exception.dart';

/// Salva credenciais da WhatsApp Cloud API da empresa (somente backend grava no Firestore).
class WhatsappCloudApiService {
  WhatsappCloudApiService(this._functions);

  final FirebaseFunctions _functions;

  Future<void> salvar({
    required String empresaId,
    required String accessToken,
    required String phoneNumberId,
    String apiVersion = 'v21.0',
  }) async {
    final callable = _functions.httpsCallable('salvarWhatsappCloudApiEmpresa');
    try {
      final result = await callable.call(<String, dynamic>{
        'empresaId': empresaId,
        'accessToken': accessToken.trim(),
        'phoneNumberId': phoneNumberId.trim(),
        'apiVersion': apiVersion.trim().isEmpty ? 'v21.0' : apiVersion.trim(),
      });
      final data = result.data;
      if (data is! Map || data['ok'] != true) {
        throw const AppException('Resposta inesperada do servidor.');
      }
    } on FirebaseFunctionsException catch (e) {
      throw AppException(_msg(e));
    }
  }

  Future<void> remover({required String empresaId}) async {
    final callable = _functions.httpsCallable('salvarWhatsappCloudApiEmpresa');
    try {
      final result = await callable.call(<String, dynamic>{
        'empresaId': empresaId,
        'remover': true,
      });
      final data = result.data;
      if (data is! Map || data['ok'] != true) {
        throw const AppException('Resposta inesperada do servidor.');
      }
    } on FirebaseFunctionsException catch (e) {
      throw AppException(_msg(e));
    }
  }

  String _msg(FirebaseFunctionsException e) {
    final m = e.message?.trim();
    if (m != null && m.isNotEmpty) return m;
    switch (e.code) {
      case 'unauthenticated':
        return 'Sessão expirada. Entre de novo no painel.';
      case 'permission-denied':
        return 'Sem permissão para alterar a integração WhatsApp.';
      case 'invalid-argument':
        return 'Dados inválidos. Preencha token e Phone number ID.';
      default:
        return 'Falha ao salvar (${e.code}).';
    }
  }
}

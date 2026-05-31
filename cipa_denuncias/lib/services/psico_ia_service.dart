import 'package:cloud_functions/cloud_functions.dart';

import '../core/errors/app_exception.dart';

/// Chama a Cloud Function [psicoIaResponder] (Gemini) após o visitante enviar mensagem no canal IA.
class PsicoIaService {
  PsicoIaService(this._functions);

  final FirebaseFunctions _functions;

  Future<void> solicitarResposta({
    required String sessionId,
    required String empresaSlug,
    required String textoUsuario,
    required String accessToken,
  }) async {
    final callable = _functions.httpsCallable('psicoIaResponder');
    await callable.call(<String, dynamic>{
      'sessionId': sessionId,
      'empresaSlug': empresaSlug.trim(),
      'textoUsuario': textoUsuario.trim(),
      'accessToken': accessToken.trim(),
    }).catchError((Object e) {
      if (e is FirebaseFunctionsException) {
        throw AppException(_mensagemFunctions(e.message, e.code));
      }
      throw AppException('$e');
    });
  }

  static String _mensagemFunctions(String? message, String? code) {
    final m = (message ?? '').trim();
    if (m.isNotEmpty) return m;

    switch (code) {
      case 'unavailable':
      case 'resource-exhausted':
        return 'O assistente de IA está temporariamente indisponível. Tente de novo em alguns minutos ou use o canal com psicólogo(a).';
      case 'failed-precondition':
        return 'Apoio com IA indisponível ou não habilitado.';
      case 'permission-denied':
        return 'Sessão inconsistente com o canal.';
      case 'not-found':
        return 'Sessão não encontrada.';
      case 'invalid-argument':
        return 'Mensagem inválida.';
      case 'internal':
        return 'Erro ao gerar resposta. Tente novamente.';
      default:
        return 'Falha (${code ?? 'desconhecido'}).';
    }
  }
}

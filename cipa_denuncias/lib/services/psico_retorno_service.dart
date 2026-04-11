import 'package:cloud_functions/cloud_functions.dart';

import '../core/errors/app_exception.dart';

class PsicoRetornoService {
  PsicoRetornoService(this._functions);

  final FirebaseFunctions _functions;

  static const _prefix = '[Apoio psicológico]';

  /// Valida protocolo + PIN no backend e devolve o id da sessão.
  Future<String> validarRetorno({
    required String empresaSlug,
    required String protocolo,
    required String pin,
  }) async {
    final slug = empresaSlug.trim();
    final p = protocolo.trim();
    final pinTrim = pin.trim();
    if (slug.isEmpty || p.isEmpty || pinTrim.isEmpty) {
      throw AppException('$_prefix Informe protocolo e PIN.');
    }

    final callable = _functions.httpsCallable('retornoPsicoSessao');
    final raw = await callable.call(<String, dynamic>{
      'empresaSlug': slug,
      'protocolo': p,
      'pin': pinTrim,
    }).catchError((Object e) {
      if (e is FirebaseFunctionsException) {
        throw AppException('$_prefix ${_mensagemFunctions(e.message, e.code)}');
      }
      throw AppException('$_prefix $e');
    });

    Map<Object?, Object?> map;
    try {
      map = Map<Object?, Object?>.from(raw.data as Map);
    } catch (e) {
      throw AppException('$_prefix Resposta inválida do servidor: $e');
    }

    if (map['ok'] != true) {
      throw AppException('$_prefix Servidor retornou ok != true.');
    }

    final id = map['sessionId'] as String?;
    if (id == null || id.isEmpty) {
      throw AppException('$_prefix Resposta inválida do servidor.');
    }
    return id;
  }

  static String _mensagemFunctions(String? message, String? code) {
    final m = (message ?? '').trim();
    if (m.isNotEmpty) return m;

    switch (code) {
      case 'not-found':
        return 'Protocolo ou PIN incorretos.';
      case 'invalid-argument':
        return 'Informe protocolo e PIN.';
      case 'failed-precondition':
        return 'Esta sessão não permite retorno por PIN.';
      case 'internal':
        return 'Erro interno. Tente novamente.';
      default:
        return 'Falha (${code ?? 'desconhecido'}).';
    }
  }
}

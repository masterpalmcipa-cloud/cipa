import 'package:cloud_functions/cloud_functions.dart';

import '../core/errors/app_exception.dart';
import '../models/psico_chat_access.dart';
import '../models/psico_sucesso_extra.dart';

class PsicoRetornoService {
  PsicoRetornoService(this._functions);

  final FirebaseFunctions _functions;

  static const _prefix = '[Apoio psicológico]';

  /// Valida protocolo + PIN no backend e devolve sessão + token de acesso.
  Future<PsicoChatAccess> validarRetorno({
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
    final token = map['accessToken'] as String?;
    if (id == null || id.isEmpty || token == null || token.isEmpty) {
      throw AppException('$_prefix Resposta inválida do servidor.');
    }
    return PsicoChatAccess(sessionId: id, accessToken: token);
  }

  /// Cria sessão nova via backend (PIN gerado no servidor).
  Future<PsicoSucessoExtra> criarSessao({
    required String empresaSlug,
    String? denunciaId,
  }) async {
    final slug = empresaSlug.trim();
    if (slug.isEmpty) throw AppException('$_prefix Canal inválido.');

    final callable = _functions.httpsCallable('criarPsicoSessaoPublica');
    final raw = await callable.call(<String, dynamic>{
      'empresaSlug': slug,
      if (denunciaId != null && denunciaId.trim().isNotEmpty) 'denunciaId': denunciaId.trim(),
    }).catchError((Object e) {
      if (e is FirebaseFunctionsException) {
        throw AppException('$_prefix ${_mensagemFunctions(e.message, e.code)}');
      }
      throw AppException('$_prefix $e');
    });

    final map = Map<Object?, Object?>.from(raw.data as Map);
    if (map['ok'] != true) throw AppException('$_prefix Servidor retornou ok != true.');

    final sessionId = map['sessionId'] as String? ?? '';
    final protocolo = map['protocolo'] as String? ?? '';
    final pin = map['pinAcompanhamento'] as String? ?? '';
    final token = map['accessToken'] as String? ?? '';
    if (sessionId.isEmpty || protocolo.isEmpty || pin.isEmpty || token.isEmpty) {
      throw AppException('$_prefix Resposta incompleta do servidor.');
    }
    return PsicoSucessoExtra(
      sessionId: sessionId,
      protocolo: protocolo,
      pinAcompanhamento: pin,
      accessToken: token,
    );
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

import 'package:cloud_functions/cloud_functions.dart';

import '../core/errors/app_exception.dart';
import '../models/acompanhamento_publico_consulta.dart';

/// Consulta pública de andamento (protocolo + PIN) via Cloud Function — sem leitura direta em `denuncias`.
class AcompanhamentoDenunciaService {
  AcompanhamentoDenunciaService(this._functions);

  final FirebaseFunctions _functions;

  static const _prefix = '[Acompanhamento]';

  Future<AcompanhamentoPublicoConsulta> consultar({
    required String protocolo,
    required String pin,
  }) async {
    final p = protocolo.trim();
    final pinTrim = pin.trim();
    if (p.isEmpty || pinTrim.isEmpty) {
      throw AppException('$_prefix Informe o protocolo e o PIN.');
    }

    final callable = _functions.httpsCallable('consultarAcompanhamentoDenuncia');
    final raw = await callable.call(<String, dynamic>{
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

    return AcompanhamentoPublicoConsulta.fromCallableMap(map);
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
        return 'Esta denúncia não permite acompanhamento por PIN.';
      case 'internal':
        return 'Erro interno. Tente novamente.';
      default:
        return 'Falha (${code ?? 'desconhecido'}).';
    }
  }
}

import 'package:cloud_functions/cloud_functions.dart';
import 'package:http/http.dart' as http;

import '../core/constants/app_constants.dart';
import '../core/errors/app_exception.dart';

/// Upload público do anexo: preparar (signed URL) → PUT → confirmar (`imagemUrl`).
class DenunciaAnexoUploadService {
  DenunciaAnexoUploadService(this._functions);

  final FirebaseFunctions _functions;

  static const _pPreparar = '[Anexo — prepararUploadAnexoDenuncia]';
  static const _pPut = '[Anexo — upload PUT (signed URL)]';
  static const _pConfirmar = '[Anexo — confirmarUploadAnexoDenuncia]';

  /// Faz upload e confirma no servidor; a URL é gravada em `denuncias` pela callable (Admin SDK).
  Future<String> uploadViaCallables({
    required String denunciaId,
    required String fileExtension,
    required List<int> bytes,
  }) async {
    if (bytes.isEmpty) {
      throw const AppException('Imagem vazia.');
    }
    if (bytes.length > AppConstants.maxImageBytes) {
      throw const AppException('Imagem muito grande (máx. 5 MB).');
    }

    final preparar = _functions.httpsCallable('prepararUploadAnexoDenuncia');
    final prepRaw = await preparar.call(<String, dynamic>{
      'denunciaId': denunciaId,
      'fileExtension': fileExtension,
    }).catchError((Object e) {
      if (e is FirebaseFunctionsException) {
        throw AppException('$_pPreparar ${_mensagemFunctions(e.message, e.code)}');
      }
      throw AppException('$_pPreparar $e');
    });

    Map<String, dynamic> prep;
    try {
      prep = Map<String, dynamic>.from(prepRaw.data as Map);
    } catch (e) {
      throw AppException('$_pPreparar Resposta inválida (não é um mapa): $e');
    }

    if (prep['ok'] != true) {
      throw AppException('$_pPreparar Servidor retornou ok != true.');
    }

    final uploadUrl = prep['uploadUrl'] as String?;
    final contentType = prep['contentType'] as String?;
    final maxBytes = (prep['maxBytes'] as num?)?.toInt() ?? AppConstants.maxImageBytes;

    if (uploadUrl == null || uploadUrl.isEmpty || contentType == null || contentType.isEmpty) {
      throw AppException(
        '$_pPreparar Faltam uploadUrl ou contentType na resposta.',
      );
    }

    if (bytes.length > maxBytes) {
      throw const AppException('Imagem muito grande (máx. 5 MB).');
    }

    late http.Response putResponse;
    try {
      putResponse = await http.put(
        Uri.parse(uploadUrl),
        headers: <String, String>{'Content-Type': contentType},
        body: bytes,
      );
    } on http.ClientException catch (e) {
      throw AppException(
        '$_pPut ${e.message} (comum em Web: CORS do bucket sem método PUT ou preflight bloqueado.)',
      );
    } on FormatException catch (e) {
      throw AppException('$_pPut URL inválida: $e');
    } catch (e) {
      throw AppException('$_pPut $e');
    }

    if (putResponse.statusCode < 200 || putResponse.statusCode >= 300) {
      final snippet = putResponse.body.length > 120
          ? '${putResponse.body.substring(0, 120)}…'
          : putResponse.body;
      throw AppException(
        '$_pPut HTTP ${putResponse.statusCode}. $snippet',
      );
    }

    final confirmar = _functions.httpsCallable('confirmarUploadAnexoDenuncia');
    final confRaw = await confirmar.call(<String, dynamic>{
      'denunciaId': denunciaId,
      'fileExtension': fileExtension,
    }).catchError((Object e) {
      if (e is FirebaseFunctionsException) {
        throw AppException('$_pConfirmar ${_mensagemFunctions(e.message, e.code)}');
      }
      throw AppException('$_pConfirmar $e');
    });

    Map<String, dynamic> conf;
    try {
      conf = Map<String, dynamic>.from(confRaw.data as Map);
    } catch (e) {
      throw AppException('$_pConfirmar Resposta inválida (não é um mapa): $e');
    }

    if (conf['ok'] != true) {
      throw AppException('$_pConfirmar Servidor retornou ok != true.');
    }

    final imagemUrl = conf['imagemUrl'] as String?;
    if (imagemUrl == null || imagemUrl.isEmpty) {
      throw AppException('$_pConfirmar Campo imagemUrl vazio na resposta.');
    }

    return imagemUrl;
  }

  static String _mensagemFunctions(String? message, String? code) {
    final m = (message ?? '').trim();
    final lower = m.toLowerCase();
    if (lower.contains('app check') || lower.contains('appcheck')) {
      return 'Validação Firebase App Check falhou ou o token expirou. Recarregue a página '
          'e tente de novo. Em desenvolvimento, registre o token de debug em Firebase '
          'Console → App Check → Gerenciar tokens de debug.';
    }
    if (m.isNotEmpty) return m;

    switch (code) {
      case 'internal':
        return 'Erro interno no servidor (código internal). Em Gen 2, confira IAM '
            '"allUsers" como Cloud Run Invoker nas funções preparar/confirmar anexo, '
            'ou redeploy com invoker público.';
      case 'unavailable':
        return 'Serviço temporariamente indisponível. Tente novamente.';
      case 'deadline-exceeded':
        return 'Tempo esgotado. Tente novamente.';
      case 'unauthenticated':
        return 'Chamada rejeitada (401). Com App Check ativo, confira token/reCAPTCHA '
            'ou recarregue a página.';
      case 'permission-denied':
        return 'Permissão negada ao chamar a função.';
      case 'invalid-argument':
        return 'Argumentos inválidos (denunciaId ou fileExtension).';
      case 'not-found':
        return 'Denúncia não encontrada no servidor.';
      case 'failed-precondition':
        return 'Pré-condição não atendida (ver mensagem do servidor se houver).';
      default:
        return 'Falha (${code ?? 'desconhecido'}).';
    }
  }
}

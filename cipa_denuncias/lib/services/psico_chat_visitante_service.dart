import 'package:cloud_functions/cloud_functions.dart';

import '../core/errors/app_exception.dart';
import '../models/psico_mensagem.dart';

class PsicoChatEstado {
  const PsicoChatEstado({
    required this.status,
    this.protocolo,
  });

  final String status;
  final String? protocolo;
}

/// Chat de apoio psicológico via callables (sem leitura direta no Firestore).
class PsicoChatVisitanteService {
  PsicoChatVisitanteService(this._functions);

  final FirebaseFunctions _functions;

  Future<PsicoChatEstado> obterEstado({
    required String sessionId,
    required String empresaSlug,
    required String accessToken,
  }) async {
    final data = await _call(
      acao: 'getEstado',
      sessionId: sessionId,
      empresaSlug: empresaSlug,
      accessToken: accessToken,
    );
    return PsicoChatEstado(
      status: data['status'] as String? ?? 'aberta',
      protocolo: data['protocolo'] as String?,
    );
  }

  Future<List<PsicoMensagem>> listarMensagens({
    required String sessionId,
    required String empresaSlug,
    required String accessToken,
  }) async {
    final data = await _call(
      acao: 'listMensagens',
      sessionId: sessionId,
      empresaSlug: empresaSlug,
      accessToken: accessToken,
      extra: {'limit': 120},
    );
    final raw = data['mensagens'];
    if (raw is! List) return [];
    final out = <PsicoMensagem>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final m = Map<String, dynamic>.from(item);
      final id = m['id'] as String? ?? '';
      final texto = m['texto'] as String? ?? '';
      final autor = m['autor'] as String? ?? '';
      final canalRaw = m['canal'] as String?;
      final createdMs = m['createdAtMs'];
      PsicoMensagemAutor autorEnum;
      switch (autor) {
        case 'psicologa':
          autorEnum = PsicoMensagemAutor.psicologa;
          break;
        case 'sistema':
          autorEnum = PsicoMensagemAutor.sistema;
          break;
        case 'ia':
          autorEnum = PsicoMensagemAutor.ia;
          break;
        default:
          autorEnum = PsicoMensagemAutor.denunciante;
      }
      PsicoMensagemCanal canal = PsicoMensagemCanal.humano;
      if (canalRaw == 'ia') canal = PsicoMensagemCanal.ia;
      out.add(
        PsicoMensagem(
          id: id,
          texto: texto,
          autor: autorEnum,
          canal: canal,
          createdAt: createdMs is int ? DateTime.fromMillisecondsSinceEpoch(createdMs) : null,
        ),
      );
    }
    return out;
  }

  Future<void> enviarMensagem({
    required String sessionId,
    required String empresaSlug,
    required String accessToken,
    required String texto,
    PsicoMensagemCanal canal = PsicoMensagemCanal.humano,
  }) async {
    await _call(
      acao: 'enviarMensagem',
      sessionId: sessionId,
      empresaSlug: empresaSlug,
      accessToken: accessToken,
      extra: {
        'texto': texto,
        'canal': canal == PsicoMensagemCanal.ia ? 'ia' : 'humano',
      },
    );
  }

  Future<Map<String, dynamic>> _call({
    required String acao,
    required String sessionId,
    required String empresaSlug,
    required String accessToken,
    Map<String, dynamic>? extra,
  }) async {
    final callable = _functions.httpsCallable('psicoChatVisitante');
    final payload = <String, dynamic>{
      'acao': acao,
      'sessionId': sessionId,
      'empresaSlug': empresaSlug.trim(),
      'accessToken': accessToken.trim(),
      if (extra != null) ...extra,
    };
    try {
      final result = await callable.call(payload);
      final data = result.data;
      if (data is! Map || data['ok'] != true) {
        throw const AppException('Resposta inesperada do servidor.');
      }
      return Map<String, dynamic>.from(data);
    } on FirebaseFunctionsException catch (e) {
      throw AppException(_msg(e));
    }
  }

  String _msg(FirebaseFunctionsException e) {
    final m = e.message?.trim();
    if (m != null && m.isNotEmpty) return m;
    switch (e.code) {
      case 'permission-denied':
        return 'Acesso expirado. Entre de novo com protocolo e PIN.';
      case 'resource-exhausted':
        return 'Muitas mensagens em pouco tempo. Aguarde e tente novamente.';
      case 'failed-precondition':
        return 'Esta conversa foi encerrada.';
      default:
        return 'Falha no chat (${e.code}).';
    }
  }
}

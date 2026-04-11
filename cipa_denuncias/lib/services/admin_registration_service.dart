import 'package:cloud_functions/cloud_functions.dart';

import '../core/errors/app_exception.dart';

/// HTTPS Callable `registrarUsuarioAdminCipa` — cria `usuarios_admin` com plano de contrato.
class AdminRegistrationService {
  AdminRegistrationService(this._functions);

  final FirebaseFunctions _functions;

  /// Callable `criarUsuarioAdminPeloDono` — só para `masterpalm26@gmail.com` (cria Auth + perfil).
  /// [empresaId] vazio: o servidor cria uma empresa nova (mesmo fluxo do cadastro público).
  Future<void> criarUsuarioPeloDono({
    required String email,
    required String password,
    required String nome,
    required String planoContrato,
    String empresaId = '',
  }) async {
    final callable = _functions.httpsCallable('criarUsuarioAdminPeloDono');
    try {
      final payload = <String, dynamic>{
        'email': email.trim(),
        'password': password,
        'nome': nome.trim(),
        'planoContrato': planoContrato.trim(),
      };
      final eid = empresaId.trim();
      if (eid.isNotEmpty) payload['empresaId'] = eid;
      final result = await callable.call(payload);
      final data = result.data;
      if (data is! Map || data['ok'] != true) {
        throw const AppException('Resposta inesperada do servidor.');
      }
    } on FirebaseFunctionsException catch (e) {
      throw AppException(_mensagemCriarDono(e), e.code);
    }
  }

  String _mensagemCriarDono(FirebaseFunctionsException e) {
    final m = e.message?.trim();
    if (m != null && m.isNotEmpty) return m;
    switch (e.code) {
      case 'invalid-argument':
        return 'Verifique e-mail, senha, nome e plano.';
      case 'already-exists':
        return 'Este e-mail já está em uso.';
      case 'permission-denied':
        return 'Apenas o dono MasterPalm pode usar este cadastro.';
      case 'failed-precondition':
        return 'Empresa não encontrada. Confira o ID em Firestore.';
      case 'unauthenticated':
        return 'Sessão inválida. Entre de novo.';
      default:
        return 'Falha ao criar usuário (${e.code}).';
    }
  }

  /// [planoContrato] omitido: cadastro sem plano — escolha no primeiro login.
  Future<void> registrarPerfil({
    required String nome,
    String? planoContrato,
  }) async {
    final callable = _functions.httpsCallable('registrarUsuarioAdminCipa');
    try {
      final payload = <String, dynamic>{'nome': nome.trim()};
      final p = planoContrato?.trim();
      if (p != null && p.isNotEmpty) {
        payload['planoContrato'] = p;
      }
      final result = await callable.call(payload);
      final data = result.data;
      if (data is! Map || data['ok'] != true) {
        throw const AppException('Resposta inesperada do servidor.');
      }
    } on FirebaseFunctionsException catch (e) {
      throw AppException(_mensagemCallable(e), e.code);
    }
  }

  String _mensagemCallable(FirebaseFunctionsException e) {
    final m = e.message?.trim();
    if (m != null && m.isNotEmpty) return m;
    switch (e.code) {
      case 'invalid-argument':
        return 'Dados inválidos. Verifique nome e plano.';
      case 'already-exists':
        return 'Este usuário já possui cadastro no painel.';
      case 'failed-precondition':
        return 'Cadastro não disponível. Verifique a configuração do servidor.';
      case 'unauthenticated':
        return 'Sessão expirada. Tente criar a conta novamente.';
      default:
        return 'Falha ao concluir cadastro (${e.code}).';
    }
  }
}

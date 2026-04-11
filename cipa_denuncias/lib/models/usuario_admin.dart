import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants/masterpalm_dono.dart';
import '../core/utils/date_utils.dart';
import 'enums.dart';

class UsuarioAdmin {
  const UsuarioAdmin({
    required this.id,
    required this.nome,
    required this.email,
    required this.empresaId,
    required this.role,
    required this.ativo,
    this.planoContrato,
    this.assinaturaStatus,
    this.trialInicio,
    this.trialFim,
    this.assinaturaExpiraEm,
    this.filiaisSlotsPagos,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String nome;
  final String email;
  /// Uma única empresa por usuário (MasterPalm CIPA). Documentos legados com `empresaIds`
  /// são lidos em [fromFirestore] (primeiro id) até migração no Firestore.
  final String empresaId;
  final String role;
  final bool ativo;

  /// `free` | `mensal` | `trimestral` | `anual` (cadastro com plano).
  final String? planoContrato;

  /// Ex.: `gratuito`, `em_trial`, `ativa` (legados podem não ter).
  final String? assinaturaStatus;

  final DateTime? trialInicio;
  final DateTime? trialFim;

  /// Fim do período pago atual (espelhado pelo backend após confirmação MP).
  final DateTime? assinaturaExpiraEm;

  /// Espelho opcional de slots de filial paga (preferir [Empresa.saasBilling]).
  final int? filiaisSlotsPagos;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Período de teste ativo (`em_trial` com data): plano free (7 dias) ou legado com trial em plano pago.
  bool get emPeriodoTrialGratis {
    if (assinaturaStatus != 'em_trial' || trialFim == null) return false;
    return DateTime.now().isBefore(trialFim!);
  }

  /// Dono MasterPalm: acesso total às configurações do app (e-mail oficial ou papel `dono`).
  bool get isDonoApp => MasterpalmDono.matchesEmail(email) || role == 'dono';

  factory UsuarioAdmin.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    final single = d['empresaId'];
    String resolved;
    if (single is String && single.trim().isNotEmpty) {
      resolved = single.trim();
    } else {
      final legacy = d['empresaIds'];
      resolved = legacy is List && legacy.isNotEmpty ? legacy.first.toString().trim() : '';
    }
    return UsuarioAdmin(
      id: doc.id,
      nome: d['nome'] as String? ?? '',
      email: d['email'] as String? ?? '',
      empresaId: resolved,
      role: d['role'] as String? ?? 'leitor',
      ativo: d['ativo'] as bool? ?? false,
      planoContrato: d['planoContrato'] as String?,
      assinaturaStatus: d['assinaturaStatus'] as String?,
      trialInicio: timestampToDateTime(d['trialInicio']),
      trialFim: timestampToDateTime(d['trialFim']),
      assinaturaExpiraEm: timestampToDateTime(d['assinaturaExpiraEm']),
      filiaisSlotsPagos: (d['filiaisSlotsPagos'] as num?)?.toInt(),
      createdAt: timestampToDateTime(d['createdAt']),
      updatedAt: timestampToDateTime(d['updatedAt']),
    );
  }

  bool podeGerenciarEmpresa(String idEmpresa) => ativo && empresaId.isNotEmpty && empresaId == idEmpresa;

  AdminRole get papelResolvido {
    final r = AdminRole.fromString(role);
    if (r != null) return r;
    if (role == 'dono') return AdminRole.admin;
    return AdminRole.leitor;
  }

  /// Somente visualização de denúncias e dados operacionais.
  bool get somenteLeitura => ativo && papelResolvido == AdminRole.leitor && !isDonoApp;

  /// Status, prioridade, notas internas, observações, andamento.
  bool get podeEditarOperacaoDenuncia =>
      ativo && (isDonoApp || papelResolvido == AdminRole.admin || papelResolvido == AdminRole.operador);

  /// Cadastro da empresa, integrações, unidades, usuários do tenant.
  bool get podeAdministrarTenant =>
      ativo && (isDonoApp || papelResolvido == AdminRole.admin);
}

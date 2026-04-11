import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/date_utils.dart';

const Object _unsetCobrancaSaasId = Object();

/// Status operacional da filial no cadastro (Firestore: `statusFilial`).
abstract class UnidadeStatusFilial {
  static const ativa = 'ativa';
  static const pendentePagamento = 'pendente_pagamento';
  static const inativa = 'inativa';
  static const cancelada = 'cancelada';
}

/// Como a filial foi ativada (Firestore: `activationType`).
abstract class UnidadeActivationType {
  static const included = 'included';
  static const paidExtra = 'paid_extra';
  static const paidExtraPending = 'paid_extra_pending';
}

/// Unidade/filial opcional — subcoleção `empresas/{empresaId}/unidades/{id}`.
class UnidadeEmpresa {
  const UnidadeEmpresa({
    required this.id,
    required this.empresaId,
    required this.nome,
    required this.slug,
    this.ativo = true,
    this.ordem = 0,
    this.createdAt,
    this.updatedAt,
    this.codigoInterno,
    this.cidade,
    this.estado,
    this.endereco,
    this.responsavel,
    this.telefone,
    this.email,
    this.observacaoInterna,
    this.statusFilial,
    this.activationType,
    this.cobrancaSaasId,
    this.activatedAt,
    this.createdByUid,
  });

  final String id;
  final String empresaId;
  final String nome;
  /// Slug único por empresa (ex.: loja-centro).
  final String slug;
  final bool ativo;
  final int ordem;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  final String? codigoInterno;
  final String? cidade;
  final String? estado;
  final String? endereco;
  final String? responsavel;
  final String? telefone;
  final String? email;
  final String? observacaoInterna;

  /// [UnidadeStatusFilial] ou legado ausente.
  final String? statusFilial;
  /// [UnidadeActivationType] ou legado ausente (= inclusa).
  final String? activationType;
  final String? cobrancaSaasId;
  final DateTime? activatedAt;
  final String? createdByUid;

  /// Status com fallback para documentos antigos.
  String get statusFilialEfetivo {
    final s = statusFilial?.trim().toLowerCase();
    if (s != null && s.isNotEmpty) return s;
    if (!ativo) return UnidadeStatusFilial.inativa;
    return UnidadeStatusFilial.ativa;
  }

  String get activationTypeEfetivo {
    final a = activationType?.trim().toLowerCase();
    if (a != null && a.isNotEmpty) return a;
    return UnidadeActivationType.included;
  }

  /// Conta no limite de filiais ativas (1 + slots): unidades operacionais no canal.
  bool get contaNoLimiteFiliaisAtivas {
    if (statusFilialEfetivo == UnidadeStatusFilial.cancelada) return false;
    if (statusFilialEfetivo == UnidadeStatusFilial.pendentePagamento) return false;
    return ativo;
  }

  bool get estaPendentePagamento => statusFilialEfetivo == UnidadeStatusFilial.pendentePagamento;

  /// Ocupa vaga no plano: ativa no canal ou aguardando pagamento para ativar filial extra.
  bool get ocupaCotaDeFiliaisNoPlano {
    if (statusFilialEfetivo == UnidadeStatusFilial.cancelada) return false;
    if (estaPendentePagamento) return true;
    return ativo;
  }

  bool get podeEditarBasico =>
      estaPendentePagamento ||
      (statusFilialEfetivo != UnidadeStatusFilial.cancelada && ativo);

  factory UnidadeEmpresa.fromFirestore(
    String empresaId,
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? {};
    return UnidadeEmpresa(
      id: doc.id,
      empresaId: empresaId,
      nome: d['nome'] as String? ?? '',
      slug: d['slug'] as String? ?? '',
      ativo: d['ativo'] as bool? ?? true,
      ordem: (d['ordem'] as num?)?.toInt() ?? 0,
      createdAt: timestampToDateTime(d['createdAt']),
      updatedAt: timestampToDateTime(d['updatedAt']),
      codigoInterno: d['codigoInterno'] as String?,
      cidade: d['cidade'] as String?,
      estado: d['estado'] as String?,
      endereco: d['endereco'] as String?,
      responsavel: d['responsavel'] as String?,
      telefone: d['telefone'] as String?,
      email: d['email'] as String?,
      observacaoInterna: d['observacaoInterna'] as String?,
      statusFilial: d['statusFilial'] as String?,
      activationType: d['activationType'] as String?,
      cobrancaSaasId: d['cobrancaSaasId'] as String?,
      activatedAt: timestampToDateTime(d['activatedAt']),
      createdByUid: d['createdByUid'] as String?,
    );
  }

  Map<String, dynamic> toCreateMap() {
    return {
      'nome': nome,
      'slug': slug,
      'ativo': ativo,
      'ordem': ordem,
      'codigoInterno': codigoInterno,
      'cidade': cidade,
      'estado': estado,
      'endereco': endereco,
      'responsavel': responsavel,
      'telefone': telefone,
      'email': email,
      'observacaoInterna': observacaoInterna,
      'statusFilial': statusFilial,
      'activationType': activationType,
      'cobrancaSaasId': cobrancaSaasId,
      'activatedAt': activatedAt != null ? Timestamp.fromDate(activatedAt!) : null,
      'createdByUid': createdByUid,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  Map<String, dynamic> toUpdateMap() {
    return {
      'nome': nome,
      'slug': slug,
      'ativo': ativo,
      'ordem': ordem,
      'codigoInterno': codigoInterno,
      'cidade': cidade,
      'estado': estado,
      'endereco': endereco,
      'responsavel': responsavel,
      'telefone': telefone,
      'email': email,
      'observacaoInterna': observacaoInterna,
      'statusFilial': statusFilial,
      'activationType': activationType,
      'cobrancaSaasId': cobrancaSaasId,
      'activatedAt': activatedAt != null ? Timestamp.fromDate(activatedAt!) : null,
      'createdByUid': createdByUid,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  UnidadeEmpresa copyWith({
    String? id,
    String? empresaId,
    String? nome,
    String? slug,
    bool? ativo,
    int? ordem,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? codigoInterno,
    String? cidade,
    String? estado,
    String? endereco,
    String? responsavel,
    String? telefone,
    String? email,
    String? observacaoInterna,
    String? statusFilial,
    String? activationType,
    Object? cobrancaSaasId = _unsetCobrancaSaasId,
    DateTime? activatedAt,
    String? createdByUid,
  }) {
    return UnidadeEmpresa(
      id: id ?? this.id,
      empresaId: empresaId ?? this.empresaId,
      nome: nome ?? this.nome,
      slug: slug ?? this.slug,
      ativo: ativo ?? this.ativo,
      ordem: ordem ?? this.ordem,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      codigoInterno: codigoInterno ?? this.codigoInterno,
      cidade: cidade ?? this.cidade,
      estado: estado ?? this.estado,
      endereco: endereco ?? this.endereco,
      responsavel: responsavel ?? this.responsavel,
      telefone: telefone ?? this.telefone,
      email: email ?? this.email,
      observacaoInterna: observacaoInterna ?? this.observacaoInterna,
      statusFilial: statusFilial ?? this.statusFilial,
      activationType: activationType ?? this.activationType,
      cobrancaSaasId: identical(cobrancaSaasId, _unsetCobrancaSaasId)
          ? this.cobrancaSaasId
          : cobrancaSaasId as String?,
      activatedAt: activatedAt ?? this.activatedAt,
      createdByUid: createdByUid ?? this.createdByUid,
    );
  }
}

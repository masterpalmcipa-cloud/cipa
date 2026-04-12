import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/date_utils.dart';
import 'politica_compliance_tipo.dart';

/// Subcoleção `empresas/{empresaId}/politicas_compliance/{id}` — governança interna (admin).
class PoliticaCompliance {
  const PoliticaCompliance({
    required this.id,
    required this.empresaId,
    required this.tipo,
    required this.titulo,
    required this.conteudo,
    required this.versao,
    this.resumo,
    this.ativo = true,
    this.publicado = false,
    this.dataPublicacao,
    this.ordem = 0,
    this.criadoPor,
    this.atualizadoPor,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String empresaId;
  final PoliticaComplianceTipo tipo;
  final String titulo;
  final String conteudo;
  final String versao;
  final String? resumo;
  final bool ativo;
  final bool publicado;
  final DateTime? dataPublicacao;
  final int ordem;
  final String? criadoPor;
  final String? atualizadoPor;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory PoliticaCompliance.fromFirestore(String empresaId, DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return PoliticaCompliance(
      id: doc.id,
      empresaId: (d['empresaId'] as String?)?.trim().isNotEmpty == true
          ? (d['empresaId'] as String).trim()
          : empresaId,
      tipo: PoliticaComplianceTipo.fromFirestore(d['tipo'] as String?),
      titulo: (d['titulo'] as String?)?.trim() ?? '',
      conteudo: (d['conteudo'] as String?) ?? '',
      versao: (d['versao'] as String?)?.trim().isNotEmpty == true ? (d['versao'] as String).trim() : '1.0',
      resumo: (d['resumo'] as String?)?.trim().isEmpty == true ? null : (d['resumo'] as String?)?.trim(),
      ativo: d['ativo'] as bool? ?? true,
      publicado: d['publicado'] as bool? ?? false,
      dataPublicacao: timestampToDateTime(d['dataPublicacao']),
      ordem: (d['ordem'] as num?)?.toInt() ?? 0,
      criadoPor: d['criadoPor'] as String?,
      atualizadoPor: d['atualizadoPor'] as String?,
      createdAt: timestampToDateTime(d['createdAt']),
      updatedAt: timestampToDateTime(d['updatedAt']),
    );
  }

  Map<String, dynamic> toCreateMap({
    required String uid,
  }) {
    return {
      'empresaId': empresaId,
      'tipo': tipo.firestoreValue,
      'titulo': titulo.trim(),
      'conteudo': conteudo,
      'versao': versao.trim(),
      if (resumo != null && resumo!.trim().isNotEmpty) 'resumo': resumo!.trim(),
      'ativo': ativo,
      'publicado': publicado,
      'ordem': ordem,
      'criadoPor': uid,
      'atualizadoPor': uid,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      if (publicado) 'dataPublicacao': FieldValue.serverTimestamp(),
    };
  }

  Map<String, dynamic> toUpdateMap({
    required String uid,
    PoliticaCompliance? anterior,
  }) {
    final map = <String, dynamic>{
      'tipo': tipo.firestoreValue,
      'titulo': titulo.trim(),
      'conteudo': conteudo,
      'versao': versao.trim(),
      'ativo': ativo,
      'publicado': publicado,
      'ordem': ordem,
      'atualizadoPor': uid,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (resumo != null && resumo!.trim().isNotEmpty) {
      map['resumo'] = resumo!.trim();
    } else {
      map['resumo'] = FieldValue.delete();
    }
    final eraPublicado = anterior?.publicado ?? false;
    if (publicado && !eraPublicado) {
      map['dataPublicacao'] = FieldValue.serverTimestamp();
    } else if (!publicado) {
      map['dataPublicacao'] = FieldValue.delete();
    }
    return map;
  }

  PoliticaCompliance copyWith({
    PoliticaComplianceTipo? tipo,
    String? titulo,
    String? conteudo,
    String? versao,
    String? resumo,
    bool? ativo,
    bool? publicado,
    int? ordem,
    DateTime? dataPublicacao,
  }) {
    return PoliticaCompliance(
      id: id,
      empresaId: empresaId,
      tipo: tipo ?? this.tipo,
      titulo: titulo ?? this.titulo,
      conteudo: conteudo ?? this.conteudo,
      versao: versao ?? this.versao,
      resumo: resumo ?? this.resumo,
      ativo: ativo ?? this.ativo,
      publicado: publicado ?? this.publicado,
      dataPublicacao: dataPublicacao ?? this.dataPublicacao,
      ordem: ordem ?? this.ordem,
      criadoPor: criadoPor,
      atualizadoPor: atualizadoPor,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}

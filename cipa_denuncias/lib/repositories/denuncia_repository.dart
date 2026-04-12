import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/denuncia.dart';
import '../models/enums.dart';

class DenunciaFiltros {
  const DenunciaFiltros({
    this.empresaId,
    this.status,
    this.categoria,
    this.prioridade,
    this.tipo,
    this.dataInicio,
    this.dataFim,
    this.busca,
  });

  final String? empresaId;
  final StatusDenuncia? status;
  final CategoriaDenuncia? categoria;
  final PrioridadeDenuncia? prioridade;
  final TipoDenuncia? tipo;
  final DateTime? dataInicio;
  final DateTime? dataFim;
  final String? busca;
}

class DenunciaRepository {
  DenunciaRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _col => _firestore.collection('denuncias');

  Future<String> create(Denuncia denuncia) async {
    final ref = await _col.add(denuncia.toCreateMap());
    return ref.id;
  }

  Future<Denuncia?> getById(String id) async {
    final d = await _col.doc(id).get();
    if (!d.exists) return null;
    return Denuncia.fromFirestore(d);
  }

  Future<Denuncia?> getByProtocolo(String protocolo) async {
    final q = await _col.where('protocolo', isEqualTo: protocolo).limit(1).get();
    if (q.docs.isEmpty) return null;
    return Denuncia.fromFirestore(q.docs.first);
  }

  Future<void> updateStatusAndObservacao({
    required String id,
    required StatusDenuncia status,
    String? observacaoInterna,
    PrioridadeDenuncia? prioridade,
    Map<String, DateTime>? etapasStatusEm,
  }) async {
    final data = <String, dynamic>{
      'status': status.firestoreValue,
      'observacaoInterna': observacaoInterna,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (prioridade != null) {
      data['prioridade'] = prioridade.firestoreValue;
    }
    if (etapasStatusEm != null && etapasStatusEm.isNotEmpty) {
      data['etapasStatusEm'] = {
        for (final e in etapasStatusEm.entries) e.key: Timestamp.fromDate(e.value),
      };
    }
    await _col.doc(id).update(data);
  }

  Future<void> updatePainelCompliance({
    required String id,
    String? responsavelAtribuicao,
    String? complianceRisco,
    String? decisaoFinal,
    String? motivoEncerramento,
  }) async {
    await _col.doc(id).update({
      'responsavelAtribuicao': responsavelAtribuicao ?? FieldValue.delete(),
      'complianceRisco': complianceRisco ?? FieldValue.delete(),
      'decisaoFinal': decisaoFinal ?? FieldValue.delete(),
      'motivoEncerramento': motivoEncerramento ?? FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updatePrioridade({
    required String id,
    required PrioridadeDenuncia prioridade,
  }) async {
    await _col.doc(id).update({
      'prioridade': prioridade.firestoreValue,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateImagemUrl(String id, String imagemUrl) async {
    await _col.doc(id).update({
      'imagemUrl': imagemUrl,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateObservacaoInterna(String id, String? observacaoInterna) async {
    await _col.doc(id).update({
      'observacaoInterna': observacaoInterna,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<List<Denuncia>> streamDenuncias(String empresaId, {int limit = 50}) {
    if (empresaId.isEmpty) return Stream.value([]);
    return _col
        .where('empresaId', isEqualTo: empresaId)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map(Denuncia.fromFirestore).toList());
  }

  /// Agregação simples no cliente (dashboard) — para volumes grandes, usar Cloud Functions + contadores.
  Future<List<Denuncia>> fetchForDashboard(String empresaId) async {
    if (empresaId.isEmpty) return [];
    final q = await _col
        .where('empresaId', isEqualTo: empresaId)
        .orderBy('createdAt', descending: true)
        .limit(500)
        .get();
    return q.docs.map(Denuncia.fromFirestore).toList();
  }
}

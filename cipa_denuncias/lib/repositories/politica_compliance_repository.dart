import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import '../models/politica_compliance.dart';

/// Políticas de compliance — `empresas/{empresaId}/politicas_compliance`.
class PoliticaComplianceRepository {
  PoliticaComplianceRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _col(String empresaId) =>
      _firestore.collection('empresas').doc(empresaId).collection('politicas_compliance');

  /// Mais recentemente atualizadas primeiro (painel admin).
  Stream<List<PoliticaCompliance>> streamTodasOrdenadasPorAtualizacao(String empresaId) {
    if (empresaId.isEmpty) return Stream.value([]);
    return _col(empresaId).orderBy('updatedAt', descending: true).snapshots().map(
          (s) => s.docs.map((d) => PoliticaCompliance.fromFirestore(empresaId, d)).toList(),
        );
  }

  Future<PoliticaCompliance?> getById(String empresaId, String politicaId) async {
    if (empresaId.isEmpty || politicaId.isEmpty) return null;
    final d = await _col(empresaId).doc(politicaId).get();
    if (!d.exists) return null;
    return PoliticaCompliance.fromFirestore(empresaId, d);
  }

  /// Leitura pública (regras: empresa ativa + documento ativo e publicado). Retorna `null` se negado ou inexistente.
  Future<PoliticaCompliance?> getByIdLeituraPublica(String empresaId, String politicaId) async {
    if (empresaId.isEmpty || politicaId.isEmpty) return null;
    try {
      final d = await _col(empresaId).doc(politicaId).get();
      if (!d.exists) return null;
      final p = PoliticaCompliance.fromFirestore(empresaId, d);
      if (!p.ativo || !p.publicado) return null;
      return p;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
  }

  /// Políticas ativas e publicadas, ordenadas por [ordem] (canal público).
  Future<List<PoliticaCompliance>> fetchPublicadasOrdenadas(String empresaId) async {
    if (empresaId.isEmpty) return [];
    final q = await _col(empresaId)
        .where('ativo', isEqualTo: true)
        .where('publicado', isEqualTo: true)
        .orderBy('ordem')
        .get();
    return q.docs.map((d) => PoliticaCompliance.fromFirestore(empresaId, d)).toList();
  }

  Future<String> create(String empresaId, PoliticaCompliance data, String uid) async {
    final ref = await _col(empresaId).add(data.toCreateMap(uid: uid));
    return ref.id;
  }

  Future<void> update(String empresaId, PoliticaCompliance data, String uid, {PoliticaCompliance? anterior}) async {
    await _col(empresaId).doc(data.id).update(data.toUpdateMap(uid: uid, anterior: anterior));
  }

  /// Inativação lógica (sem exclusão física — alinhado a regras `delete: false`).
  Future<void> definirAtivo(String empresaId, String politicaId, bool ativo, String uid) async {
    await _col(empresaId).doc(politicaId).update({
      'ativo': ativo,
      'atualizadoPor': uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}

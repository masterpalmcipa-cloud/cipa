import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/unidade_empresa.dart';

class UnidadeEmpresaRepository {
  UnidadeEmpresaRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _col(String empresaId) =>
      _firestore.collection('empresas').doc(empresaId).collection('unidades');

  Stream<List<UnidadeEmpresa>> streamAtivasOrdenadas(String empresaId) {
    if (empresaId.isEmpty) return Stream.value([]);
    return _col(empresaId)
        .where('ativo', isEqualTo: true)
        .orderBy('ordem')
        .snapshots()
        .map((s) => s.docs.map((d) => UnidadeEmpresa.fromFirestore(empresaId, d)).toList());
  }

  /// Todas as filiais (ativas e inativas), para o painel administrativo.
  Stream<List<UnidadeEmpresa>> streamTodasOrdenadas(String empresaId) {
    if (empresaId.isEmpty) return Stream.value([]);
    return _col(empresaId).orderBy('ordem').snapshots().map(
          (s) => s.docs.map((d) => UnidadeEmpresa.fromFirestore(empresaId, d)).toList(),
        );
  }

  Future<UnidadeEmpresa?> getBySlug(String empresaId, String slug) async {
    if (empresaId.isEmpty || slug.isEmpty) return null;
    final q = await _col(empresaId).where('slug', isEqualTo: slug).where('ativo', isEqualTo: true).limit(1).get();
    if (q.docs.isEmpty) return null;
    return UnidadeEmpresa.fromFirestore(empresaId, q.docs.first);
  }

  Future<String> create(String empresaId, UnidadeEmpresa u) async {
    final ref = await _col(empresaId).add(u.toCreateMap());
    return ref.id;
  }

  Future<void> update(String empresaId, UnidadeEmpresa u) async {
    await _col(empresaId).doc(u.id).update(u.toUpdateMap());
  }

  Future<void> delete(String empresaId, String unidadeId) async {
    await _col(empresaId).doc(unidadeId).delete();
  }

  /// Slug único por empresa (entre documentos existentes).
  Future<bool> slugDisponivel(
    String empresaId,
    String slug, {
    String? excludeUnidadeId,
  }) async {
    final s = slug.trim().toLowerCase();
    if (empresaId.isEmpty || s.isEmpty) return false;
    final q = await _col(empresaId).where('slug', isEqualTo: s).limit(8).get();
    for (final d in q.docs) {
      if (excludeUnidadeId != null && d.id == excludeUnidadeId) continue;
      final st = (d.data()['statusFilial'] as String?)?.trim().toLowerCase();
      if (st == 'cancelada') continue;
      return false;
    }
    return true;
  }
}

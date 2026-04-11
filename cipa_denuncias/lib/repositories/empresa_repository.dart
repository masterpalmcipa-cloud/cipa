import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/errors/app_exception.dart';
import '../models/empresa.dart';

class EmpresaRepository {
  EmpresaRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _col =>
      _firestore.collection('empresas');

  Future<Empresa?> getBySlug(String slug) async {
    final q = await _col.where('slug', isEqualTo: slug).limit(1).get();
    if (q.docs.isEmpty) return null;
    return Empresa.fromFirestore(q.docs.first);
  }

  Future<Empresa?> getById(String id) async {
    final d = await _col.doc(id).get();
    if (!d.exists) return null;
    return Empresa.fromFirestore(d);
  }

  Stream<List<Empresa>> streamForAdmin(String empresaId) {
    if (empresaId.isEmpty) {
      return Stream.value([]);
    }
    return _col.doc(empresaId).snapshots().map((s) {
      if (!s.exists) return <Empresa>[];
      return [Empresa.fromFirestore(s)];
    });
  }

  Future<List<Empresa>> listForAdmin(String empresaId) async {
    if (empresaId.isEmpty) return [];
    final d = await _col.doc(empresaId).get();
    if (!d.exists) return [];
    return [Empresa.fromFirestore(d)];
  }

  Future<String> create(Empresa empresa) async {
    if (empresa.id.isEmpty) {
      final ref = await _col.add(empresa.toCreateMap());
      return ref.id;
    }
    await _col.doc(empresa.id).set(empresa.toCreateMap(), SetOptions(merge: true));
    return empresa.id;
  }

  Future<void> update(Empresa empresa) async {
    await _col.doc(empresa.id).update(empresa.toUpdateMap());
  }

  Future<void> ensureSlugUnique(String slug, {String? excludeId}) async {
    final q = await _col.where('slug', isEqualTo: slug).limit(2).get();
    for (final d in q.docs) {
      if (excludeId != null && d.id == excludeId) continue;
      throw const AppException('Já existe uma empresa com este slug.');
    }
  }
}

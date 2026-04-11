import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/empresa_integracoes.dart';

class EmpresaIntegracoesRepository {
  EmpresaIntegracoesRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _col => _firestore.collection('empresa_integracoes');

  Future<EmpresaIntegracoes?> getByEmpresaId(String empresaId) async {
    if (empresaId.isEmpty) return null;
    final d = await _col.doc(empresaId).get();
    if (!d.exists) return null;
    return EmpresaIntegracoes.fromFirestore(d);
  }

  Stream<EmpresaIntegracoes?> streamByEmpresaId(String empresaId) {
    if (empresaId.isEmpty) return Stream.value(null);
    return _col.doc(empresaId).snapshots().map((s) {
      if (!s.exists) return null;
      return EmpresaIntegracoes.fromFirestore(s);
    });
  }

  Future<void> save(EmpresaIntegracoes cfg) async {
    await _col.doc(cfg.empresaId).set(cfg.toWriteMap(), SetOptions(merge: true));
  }
}

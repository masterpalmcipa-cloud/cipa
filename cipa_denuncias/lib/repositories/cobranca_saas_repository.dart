import 'package:cloud_firestore/cloud_firestore.dart';

/// Histórico `cobrancas_saas` (leitura).
class CobrancaSaasRepository {
  CobrancaSaasRepository(this._firestore);

  final FirebaseFirestore _firestore;

  Stream<List<Map<String, dynamic>>> streamPorEmpresa(String empresaId, {int limit = 40}) {
    if (empresaId.isEmpty) return Stream.value(const []);
    return _firestore
        .collection('cobrancas_saas')
        .where('empresaId', isEqualTo: empresaId)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map((d) => {...d.data(), 'id': d.id}).toList());
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/denuncia_nota_interna.dart';

class DenunciaNotaInternaRepository {
  DenunciaNotaInternaRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _col => _firestore.collection('denuncias_notas_internas');

  Stream<List<DenunciaNotaInterna>> streamPorDenuncia(String empresaId, String denunciaId) {
    if (empresaId.isEmpty || denunciaId.isEmpty) return Stream.value([]);
    return _col
        .where('empresaId', isEqualTo: empresaId)
        .where('denunciaId', isEqualTo: denunciaId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(DenunciaNotaInterna.fromFirestore).toList());
  }

  Future<String> add(DenunciaNotaInterna n) async {
    final ref = await _col.add(n.toCreateMap());
    return ref.id;
  }

  Future<void> updateTexto(String id, String texto) async {
    await _col.doc(id).update({
      'texto': texto,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/denuncia_historico.dart';

class DenunciaHistoricoRepository {
  DenunciaHistoricoRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _col =>
      _firestore.collection('denuncia_historico');

  Future<void> add(DenunciaHistorico item) async {
    await _col.add(item.toFirestore());
  }

  Stream<List<DenunciaHistorico>> streamByDenuncia(String denunciaId) {
    return _col
        .where('denunciaId', isEqualTo: denunciaId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(DenunciaHistorico.fromFirestore).toList());
  }
}

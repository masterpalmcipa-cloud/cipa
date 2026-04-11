import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/log_envio.dart';

class LogEnvioRepository {
  LogEnvioRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _col => _firestore.collection('logs_envio');

  Stream<List<LogEnvio>> streamByDenuncia(String denunciaId) {
    return _col
        .where('denunciaId', isEqualTo: denunciaId)
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots()
        .map((s) => s.docs.map(LogEnvio.fromFirestore).toList());
  }
}

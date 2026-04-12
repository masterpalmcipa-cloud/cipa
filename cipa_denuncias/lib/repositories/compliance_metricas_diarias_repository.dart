import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/compliance_metricas_diaria.dart';

class ComplianceMetricasDiariasRepository {
  ComplianceMetricasDiariasRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _sub(String empresaId) =>
      _firestore.collection('empresas').doc(empresaId).collection('compliance_metricas_diarias');

  /// Leituras paralelas por id de dia (`yyyy-mm-dd`).
  Future<List<ComplianceMetricasDiaria?>> fetchByDayKeys(String empresaId, List<String> dayKeys) async {
    if (empresaId.trim().isEmpty || dayKeys.isEmpty) return [];
    final sub = _sub(empresaId);
    final snaps = await Future.wait(dayKeys.map((k) => sub.doc(k).get()));
    return snaps.map((s) {
      if (!s.exists) return null;
      return ComplianceMetricasDiaria.fromSnapshot(s);
    }).toList();
  }
}

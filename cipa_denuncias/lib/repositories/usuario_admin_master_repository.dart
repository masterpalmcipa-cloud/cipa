import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/marketing_site_config.dart';
import '../models/usuario_admin.dart';

/// Operações restritas ao dono MasterPalm (regras Firestore + `UsuarioAdmin.isDonoApp`).
class UsuarioAdminMasterRepository {
  UsuarioAdminMasterRepository(this._firestore);

  final FirebaseFirestore _firestore;

  static const String collectionConfig = 'config';
  static const String docConfigApp = 'app';
  static const String docMarketingSite = 'marketing_site';

  /// Lista todos os perfis administrativos (snapshot contínuo).
  Stream<List<UsuarioAdmin>> streamTodosUsuariosAdmin() {
    return _firestore.collection('usuarios_admin').snapshots().map((snap) {
      final list = snap.docs.map(UsuarioAdmin.fromFirestore).toList();
      list.sort((a, b) => a.email.toLowerCase().compareTo(b.email.toLowerCase()));
      return list;
    });
  }

  Future<void> atualizarUsuarioAdmin(String uid, Map<String, dynamic> dados) async {
    await _firestore.collection('usuarios_admin').doc(uid).update({
      ...dados,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> streamConfigApp() {
    return _firestore.collection(collectionConfig).doc(docConfigApp).snapshots();
  }

  Future<void> salvarConfigApp(Map<String, dynamic> dados) async {
    await _firestore.collection(collectionConfig).doc(docConfigApp).set(
          {
            ...dados,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
  }

  /// Landing pública — leitura também sem login (regras Firestore em `config/marketing_site`).
  Stream<DocumentSnapshot<Map<String, dynamic>>> streamMarketingSite() {
    return _firestore.collection(collectionConfig).doc(docMarketingSite).snapshots();
  }

  Future<void> salvarMarketingSite(MarketingSiteConfig config) async {
    await _firestore.collection(collectionConfig).doc(docMarketingSite).set(
          {
            ...config.toFirestore(),
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
  }
}

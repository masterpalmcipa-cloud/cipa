import 'package:firebase_auth/firebase_auth.dart';

import '../core/errors/app_exception.dart';
import '../models/usuario_admin.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthRepository {
  AuthRepository(this._auth, this._firestore);

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  Future<String> signIn(String email, String password) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(email: email, password: password);
      return cred.user?.uid ?? '';
    } on FirebaseAuthException catch (e) {
      throw AppException(_mensagemAuth(e), e.code);
    }
  }

  /// Cria usuário no Firebase Auth (e-mail/senha). Não cria `usuarios_admin` — use a callable depois.
  Future<void> signUp(String email, String password) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
      await cred.user?.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw AppException(_mensagemAuth(e), e.code);
    }
  }

  /// Remove a conta atual e encerra sessão (ex.: rollback após falha no cadastro do perfil).
  Future<void> deleteCurrentUserAndSignOut() async {
    final u = _auth.currentUser;
    if (u != null) {
      try {
        await u.delete();
      } on FirebaseAuthException {
        await _auth.signOut();
        rethrow;
      }
    }
    await _auth.signOut();
  }

  Future<void> signOut() => _auth.signOut();

  /// Recarrega o usuário (ex.: após verificar e-mail no link).
  /// No web, [getIdToken] força atualização do token para [emailVerified] refletir no cliente.
  Future<void> reloadCurrentUser() async {
    final u = _auth.currentUser;
    if (u == null) return;
    await u.reload();
    await u.getIdToken(true);
  }

  /// Envia link de verificação para o e-mail da conta atual.
  Future<void> sendEmailVerification() async {
    final u = _auth.currentUser;
    if (u == null || u.emailVerified) return;
    await u.sendEmailVerification();
  }

  String _mensagemAuth(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'Este e-mail já está cadastrado. Tente entrar ou use outro e-mail.';
      case 'weak-password':
        return 'Senha muito fraca. Use pelo menos 8 caracteres.';
      case 'invalid-email':
        return 'E-mail inválido.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'E-mail ou senha incorretos.';
      case 'user-not-found':
        return 'Não há conta com este e-mail.';
      case 'too-many-requests':
        return 'Muitas tentativas. Aguarde e tente de novo.';
      default:
        return e.message ?? 'Falha na autenticação';
    }
  }

  Future<UsuarioAdmin?> fetchUsuarioAdmin(String uid) async {
    final d = await _firestore.collection('usuarios_admin').doc(uid).get();
    if (!d.exists) return null;
    return UsuarioAdmin.fromFirestore(d);
  }

  /// Após callable criar `usuarios_admin`, o cliente pode ler com ligeiro atraso.
  Future<UsuarioAdmin?> fetchUsuarioAdminComRetry(String uid, {int tentativas = 10}) async {
    for (var i = 0; i < tentativas; i++) {
      final u = await fetchUsuarioAdmin(uid);
      if (u != null) return u;
      await Future<void>.delayed(Duration(milliseconds: 200 + (i * 150)));
    }
    return null;
  }

  Stream<UsuarioAdmin?> usuarioAdminStream(String uid) {
    return _firestore.collection('usuarios_admin').doc(uid).snapshots().map((s) {
      if (!s.exists) return null;
      return UsuarioAdmin.fromFirestore(s);
    });
  }
}

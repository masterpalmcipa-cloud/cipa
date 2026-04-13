import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/empresa.dart';
import '../models/marketing_site_config.dart';
import '../models/saas_billing.dart';
import '../models/usuario_admin.dart';

/// Operações restritas ao dono MasterPalm (regras Firestore + e-mail em Authentication).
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

  /// Ajuste manual de plano/cobrança pelo dono MasterPalm: espelha em `usuarios_admin` e em `empresas/{id}.saasBilling`
  /// (o app prioriza o billing da empresa em [SaasAccessPolicy]).
  Future<void> aplicarPlanoManualDono({
    required String usuarioUid,
    required String empresaId,
    required String planoContrato,
    required String assinaturaStatus,
    required int filiaisSlotsPagos,
    required Map<String, dynamic> patchUsuarioAdmin,
  }) async {
    final usuarioRef = _firestore.collection('usuarios_admin').doc(usuarioUid);
    final usuarioUpdate = {
      ...patchUsuarioAdmin,
      'planoContrato': planoContrato,
      'assinaturaStatus': assinaturaStatus,
      'filiaisSlotsPagos': filiaisSlotsPagos,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (empresaId.trim().isEmpty) {
      await usuarioRef.update(usuarioUpdate);
      return;
    }

    final empRef = _firestore.collection('empresas').doc(empresaId.trim());
    final empSnap = await empRef.get();
    if (!empSnap.exists) {
      await usuarioRef.update(usuarioUpdate);
      return;
    }

    final emp = Empresa.fromFirestore(empSnap);
    final prev = emp.saasBilling ?? const SaasBilling();
    final merged = _mergeSaasParaDonoManual(
      prev,
      planoContrato: planoContrato,
      assinaturaStatus: assinaturaStatus,
      filiaisSlotsPagos: filiaisSlotsPagos,
    );

    final batch = _firestore.batch();
    batch.update(usuarioRef, usuarioUpdate);
    batch.update(empRef, {
      'saasBilling': merged.toFirestoreMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  static SaasBilling _mergeSaasParaDonoManual(
    SaasBilling prev, {
    required String planoContrato,
    required String assinaturaStatus,
    required int filiaisSlotsPagos,
  }) {
    var pc = planoContrato.trim().toLowerCase();
    final st = assinaturaStatus.trim().toLowerCase();

    if (st == 'bloqueada_dono' && (pc == 'pendente_escolha' || pc.isEmpty)) {
      pc = 'free';
    }

    var onboarding = pc == 'pendente_escolha' || st == 'pendente_escolha';
    DateTime? tIni = prev.trialInicio;
    DateTime? tFim = prev.trialFim;
    DateTime? exp = prev.assinaturaExpiraEm;

    if (st == 'bloqueada_dono') {
      onboarding = false;
    } else if (st == 'ativa' && (pc == 'mensal' || pc == 'trimestral' || pc == 'anual')) {
      tIni = null;
      tFim = null;
    } else if (st == 'ativa' && pc == 'free') {
      tIni = null;
      tFim = null;
    }

    return SaasBilling(
      planoContrato: pc.isEmpty ? null : pc,
      assinaturaStatus: st.isEmpty ? null : st,
      trialInicio: tIni,
      trialFim: tFim,
      assinaturaExpiraEm: exp,
      filiaisSlotsPagos: filiaisSlotsPagos,
      ownerUserId: prev.ownerUserId,
      onboardingPlanoPendente: onboarding,
      renovacaoCancelada: st == 'bloqueada_dono' ? false : prev.renovacaoCancelada,
      primeiroPagamentoProBonusAplicado: prev.primeiroPagamentoProBonusAplicado,
      garantiaReembolsoAte: prev.garantiaReembolsoAte,
      garantiaReembolsoEfetuado: prev.garantiaReembolsoEfetuado,
    );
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

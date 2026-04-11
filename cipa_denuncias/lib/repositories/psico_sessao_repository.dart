import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/pin_acompanhamento_utils.dart';
import '../core/utils/protocol_generator.dart';
import '../models/empresa.dart';
import '../models/psico_mensagem.dart';
import '../models/psico_sessao.dart';

class PsicoSessaoRepository {
  PsicoSessaoRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _col => _firestore.collection('psico_sessoes');

  CollectionReference<Map<String, dynamic>> _mensagens(String sessionId) =>
      _col.doc(sessionId).collection('mensagens');

  /// Cria sessão anônima com protocolo + PIN (hash no Firestore) para retorno à conversa.
  Future<PsicoNovaSessaoResult> criarSessao({
    required Empresa empresa,
    String? denunciaId,
  }) async {
    final d = denunciaId?.trim();
    final protocolo = gerarProtocoloPsicoSugerido();
    final pinAcompanhamento = gerarPinAcompanhamentoNumerico();
    final pinSalt = gerarPinSaltHex();
    final pinHash = hashPinAcompanhamento(pinAcompanhamento, pinSalt);

    // Alinhar com firestore.rules (psicoSessaoCreateValido): sem chave denunciaId quando null;
    // empresaId/empresaSlug trim para bater com empresaValidaParaDenuncia.
    final empresaId = empresa.id.trim();
    final empresaSlug = empresa.slug.trim();
    final data = <String, dynamic>{
      'empresaId': empresaId,
      'empresaSlug': empresaSlug,
      'status': PsicoSessaoStatus.aberta.firestoreValue,
      'protocolo': protocolo,
      'pinSalt': pinSalt,
      'pinHash': pinHash,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (d != null && d.isNotEmpty) {
      data['denunciaId'] = d;
    }
    final ref = await _col.add(data);
    return PsicoNovaSessaoResult(
      sessionId: ref.id,
      protocolo: protocolo,
      pinAcompanhamento: pinAcompanhamento,
    );
  }

  Future<PsicoSessao?> getSessao(String sessionId) async {
    final d = await _col.doc(sessionId).get();
    if (!d.exists) return null;
    return PsicoSessao.fromFirestore(d);
  }

  Stream<PsicoSessao?> streamSessao(String sessionId) {
    return _col.doc(sessionId).snapshots().map((s) {
      if (!s.exists) return null;
      return PsicoSessao.fromFirestore(s);
    });
  }

  Stream<List<PsicoMensagem>> streamMensagens(String sessionId) {
    return _mensagens(sessionId).orderBy('createdAt', descending: false).snapshots().map(
          (s) => s.docs.map(PsicoMensagem.fromFirestore).toList(),
        );
  }

  Future<void> enviarMensagemDenunciante(
    String sessionId,
    String texto, {
    PsicoMensagemCanal canal = PsicoMensagemCanal.humano,
  }) async {
    final t = texto.trim();
    if (t.isEmpty) return;
    final data = <String, dynamic>{
      'texto': t,
      'autor': PsicoMensagemAutor.denunciante.firestoreValue,
      'createdAt': FieldValue.serverTimestamp(),
    };
    if (canal != PsicoMensagemCanal.humano) {
      data['canal'] = canal.firestoreValue;
    }
    await _mensagens(sessionId).add(data);
    await _col.doc(sessionId).update({'updatedAt': FieldValue.serverTimestamp()});
  }

  Future<void> enviarMensagemPsicologa(String sessionId, String texto) async {
    final t = texto.trim();
    if (t.isEmpty) return;
    await _mensagens(sessionId).add({
      'texto': t,
      'autor': PsicoMensagemAutor.psicologa.firestoreValue,
      'createdAt': FieldValue.serverTimestamp(),
    });
    final ref = _col.doc(sessionId);
    final snap = await ref.get();
    final st = snap.data()?['status'] as String?;
    final update = <String, dynamic>{
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (st == PsicoSessaoStatus.aberta.firestoreValue) {
      update['status'] = PsicoSessaoStatus.emAtendimento.firestoreValue;
    }
    await ref.update(update);
  }

  Future<void> atualizarStatus(String sessionId, PsicoSessaoStatus status) async {
    await _col.doc(sessionId).update({
      'status': status.firestoreValue,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Painel: sessões da empresa do admin, mais recentes primeiro.
  Stream<List<PsicoSessao>> streamSessoesAdmin(String empresaId, {int limit = 100}) {
    if (empresaId.isEmpty) return Stream.value([]);
    return _col
        .where('empresaId', isEqualTo: empresaId)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map(PsicoSessao.fromFirestore).toList());
  }
}

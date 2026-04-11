import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/date_utils.dart';

enum PsicoMensagemAutor {
  denunciante('denunciante'),
  psicologa('psicologa'),
  /// Mensagem automática (boas-vindas, prazo) — exibida como psicologia institucional.
  sistema('sistema'),
  /// Resposta do assistente de IA (não substitui profissional).
  ia('ia');

  const PsicoMensagemAutor(this.firestoreValue);
  final String firestoreValue;

  static PsicoMensagemAutor? fromString(String? v) {
    if (v == null) return null;
    for (final e in PsicoMensagemAutor.values) {
      if (e.firestoreValue == v) return e;
    }
    return null;
  }
}

/// Canal da mensagem quando o visitante escreve: atendimento humano ou fluxo com IA.
enum PsicoMensagemCanal {
  humano('humano'),
  ia('ia');

  const PsicoMensagemCanal(this.firestoreValue);
  final String firestoreValue;

  static PsicoMensagemCanal? fromString(String? v) {
    if (v == null) return null;
    for (final e in PsicoMensagemCanal.values) {
      if (e.firestoreValue == v) return e;
    }
    return null;
  }
}

class PsicoMensagem {
  const PsicoMensagem({
    required this.id,
    required this.texto,
    required this.autor,
    this.canal,
    this.createdAt,
  });

  final String id;
  final String texto;
  final PsicoMensagemAutor autor;
  /// Só para mensagens do visitante: conversa com humano ou com IA.
  final PsicoMensagemCanal? canal;
  final DateTime? createdAt;

  factory PsicoMensagem.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return PsicoMensagem(
      id: doc.id,
      texto: d['texto'] as String? ?? '',
      autor: PsicoMensagemAutor.fromString(d['autor'] as String?) ?? PsicoMensagemAutor.denunciante,
      canal: PsicoMensagemCanal.fromString(d['canal'] as String?),
      createdAt: timestampToDateTime(d['createdAt']),
    );
  }
}

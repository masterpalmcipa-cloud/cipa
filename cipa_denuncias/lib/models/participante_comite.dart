/// Participante do comitê no caso — snapshot mínimo (`uid` + nome para exibição).
class ParticipanteComiteRef {
  const ParticipanteComiteRef({required this.uid, required this.nome});

  final String uid;
  final String nome;

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'nome': nome,
      };

  static ParticipanteComiteRef? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final uid = raw['uid']?.toString().trim() ?? '';
    if (uid.isEmpty) return null;
    final nome = raw['nome']?.toString().trim() ?? '';
    return ParticipanteComiteRef(uid: uid, nome: nome);
  }

  @override
  bool operator ==(Object other) =>
      other is ParticipanteComiteRef && other.uid == uid && other.nome == nome;

  @override
  int get hashCode => Object.hash(uid, nome);
}

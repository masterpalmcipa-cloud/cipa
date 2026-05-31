/// Credencial de acesso ao chat público (não colocar na URL).
class PsicoChatAccess {
  const PsicoChatAccess({
    required this.sessionId,
    required this.accessToken,
  });

  final String sessionId;
  final String accessToken;
}

/// Dados exibidos uma vez após criar sessão de apoio psicológico (PIN não vai na URL).
class PsicoSucessoExtra {
  const PsicoSucessoExtra({
    required this.sessionId,
    required this.protocolo,
    required this.pinAcompanhamento,
  });

  final String sessionId;
  final String protocolo;
  final String pinAcompanhamento;
}

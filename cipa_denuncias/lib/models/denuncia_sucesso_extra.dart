/// Argumentos passados ao GoRouter na tela de sucesso (PIN não vai na URL).
class DenunciaSucessoExtra {
  const DenunciaSucessoExtra({
    required this.protocolo,
    required this.pinAcompanhamento,
  });

  final String protocolo;
  final String pinAcompanhamento;
}

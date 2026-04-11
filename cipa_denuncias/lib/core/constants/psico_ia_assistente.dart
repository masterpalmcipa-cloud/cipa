/// Textos e valores padrão do assistente de IA (alinhar com `psico_ia_assistente.ts` nas Functions).
class PsicoIaAssistente {
  PsicoIaAssistente._();

  /// Igual a [PSICO_IA_MODELO_PADRAO] no backend.
  static const String modeloGeminiPadrao = 'gemini-2.5-flash';

  /// Igual a [PSICO_IA_TEMPERATURA_PADRAO] no backend.
  static const double temperaturaPadrao = 0.78;

  /// Exibição em campo de texto (pt-BR).
  static const String temperaturaPadraoBr = '0,78';

  /// Aviso abaixo do seletor “Apoio com IA” no chat público.
  static const String avisoModoIa = 'Conversa rápida e natural, focada em apoio emocional no trabalho. '
      'Se o assunto sair desse foco, o assistente pode pedir para voltarmos ao tema. '
      'Pedidos voltados a prejudicar a empresa são encaminhados ao RH pelos canais oficiais. '
      'Não é psicólogo(a), não diagnostica e não substitui emergência nem o atendimento humano.';

  /// Dica na configuração do admin quando o campo de prompt customizado está vazio.
  static const String dicaPromptOpcionalAdmin =
      'Se deixar em branco, o sistema usa o assistente padrão (persona CIPA) definido no servidor.';

  /// Texto do campo temperatura quando [temperatura] é null (usa padrão no servidor).
  static String textoTemperaturaParaCampo(double? temperatura) {
    if (temperatura == null) return temperaturaPadraoBr;
    final s = temperatura.toString();
    return s.contains('.') ? s.replaceAll('.', ',') : s;
  }

  /// Modelo exibido no admin quando Firestore está vazio.
  static String textoModeloParaCampo(String? modelo) {
    final m = modelo?.trim();
    if (m == null || m.isEmpty) return modeloGeminiPadrao;
    return m;
  }
}

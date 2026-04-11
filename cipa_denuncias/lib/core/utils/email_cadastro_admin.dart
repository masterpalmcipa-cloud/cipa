/// Validação de e-mail para cadastro no painel (reduz contas descartáveis/abuso de trial).
class EmailCadastroAdmin {
  EmailCadastroAdmin._();

  /// Domínios temporários conhecidos — bloqueados no cadastro público.
  static const Set<String> _dominiosBloqueados = {
    'mailinator.com',
    'guerrillamail.com',
    '10minutemail.com',
    'yopmail.com',
    'tempmail.com',
    'throwaway.email',
    'trashmail.com',
    'fakeinbox.com',
    'maildrop.cc',
    'getnada.com',
    'sharklasers.com',
  };

  /// Retorna mensagem de erro ou null se válido.
  static String? validarOuErro(String? raw) {
    final e = raw?.trim().toLowerCase() ?? '';
    if (e.isEmpty) return 'Informe o e-mail.';
    if (e.length > 254) return 'E-mail muito longo.';
    final at = e.indexOf('@');
    if (at < 1) return 'E-mail inválido.';
    final local = e.substring(0, at);
    final domain = e.substring(at + 1);
    if (local.isEmpty || domain.isEmpty) return 'E-mail inválido.';
    if (local.length < 3) {
      return 'Use um e-mail válido com pelo menos 3 caracteres antes do @.';
    }
    if (!domain.contains('.')) return 'Informe um domínio de e-mail válido.';
    final parts = domain.split('.');
    final tld = parts.isNotEmpty ? parts.last : '';
    if (tld.length < 2) return 'Domínio de e-mail inválido.';
    if (domain.startsWith('.') || domain.endsWith('.')) return 'Domínio inválido.';
    if (_dominiosBloqueados.contains(domain)) {
      return 'Este tipo de e-mail temporário não é aceito. Use um e-mail corporativo ou pessoal estável.';
    }
    // Formato geral (sem RFC completa, suficiente para bloquear lixo óbvio)
    final re = RegExp(r'^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$');
    if (!re.hasMatch(e)) return 'Formato de e-mail inválido.';
    return null;
  }
}

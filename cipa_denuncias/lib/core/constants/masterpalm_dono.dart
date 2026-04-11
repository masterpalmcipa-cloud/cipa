/// Conta com poderes de dono do produto (configurações globais, usuários, etc.).
/// O e-mail deve coincidir com o cadastro em Authentication e em `usuarios_admin`.
abstract final class MasterpalmDono {
  static const String email = 'masterpalm26@gmail.com';

  static bool matchesEmail(String? e) {
    if (e == null) return false;
    return e.trim().toLowerCase() == email;
  }
}

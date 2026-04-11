/// Opcional: preenchimento automático do login **somente em debug**, via compile-time defines.
///
/// Exemplo:
/// `flutter run -d chrome --dart-define=CIPA_DEBUG_ADMIN_EMAIL=seu@email.com --dart-define=CIPA_DEBUG_ADMIN_PASSWORD=suaSenha`
///
/// Não versionar senhas reais; use valores locais ou CI secreto.
abstract final class DefaultAdminLogin {
  static const String email = String.fromEnvironment(
    'CIPA_DEBUG_ADMIN_EMAIL',
    defaultValue: '',
  );
  static const String password = String.fromEnvironment(
    'CIPA_DEBUG_ADMIN_PASSWORD',
    defaultValue: '',
  );
}

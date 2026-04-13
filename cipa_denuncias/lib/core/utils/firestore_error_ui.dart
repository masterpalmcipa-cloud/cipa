/// Deteção de erros comuns do cliente Firestore para mensagens úteis na UI.
abstract final class FirestoreErrorUi {
  static bool isPermissionDenied(Object e) {
    final s = e.toString();
    return s.contains('permission-denied') || s.contains('PERMISSION_DENIED');
  }
}

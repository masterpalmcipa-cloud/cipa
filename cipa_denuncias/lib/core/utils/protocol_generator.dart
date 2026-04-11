import 'package:uuid/uuid.dart';

/// Protocolo único sem consulta ao Firestore (denúncia pública é anônima e não pode ler `denuncias`).
String gerarProtocoloSugerido() {
  final now = DateTime.now();
  final y = now.year.toString().padLeft(4, '0');
  final m = now.month.toString().padLeft(2, '0');
  final d = now.day.toString().padLeft(2, '0');
  final suffix = const Uuid().v4().split('-').first;
  return 'CIPA-$y$m$d-$suffix';
}

/// Protocolo legível para sessão de apoio psicológico (anonimato + retorno com PIN).
String gerarProtocoloPsicoSugerido() {
  final now = DateTime.now();
  final y = now.year.toString().padLeft(4, '0');
  final m = now.month.toString().padLeft(2, '0');
  final d = now.day.toString().padLeft(2, '0');
  final suffix = const Uuid().v4().split('-').first;
  return 'PSICO-$y$m$d-$suffix';
}

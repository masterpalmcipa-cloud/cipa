import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Gera PIN numérico de [digitos] (padrão 6) com [Random.secure].
String gerarPinAcompanhamentoNumerico({int digitos = 6}) {
  if (digitos < 4 || digitos > 12) {
    throw ArgumentError.value(digitos, 'digitos', 'Use entre 4 e 12.');
  }
  final r = Random.secure();
  final max = pow(10, digitos).toInt();
  final n = r.nextInt(max);
  return n.toString().padLeft(digitos, '0');
}

/// Salt aleatório em hex (32 caracteres = 16 bytes).
String gerarPinSaltHex() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  return b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
}

/// SHA-256 em hex minúsculo de `pin + salt` (mesmo algoritmo da Cloud Function).
String hashPinAcompanhamento(String pin, String pinSalt) {
  final bytes = utf8.encode('$pin$pinSalt');
  return sha256.convert(bytes).toString();
}

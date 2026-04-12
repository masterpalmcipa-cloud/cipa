import 'package:flutter/widgets.dart';

/// Evita [jumpTo] a cada rebuild: só rola ao fim quando há mensagens novas e o usuário já estava no fim
/// (ou é a primeira carga), ou quando [force] pede (ex.: envio de mensagem).
bool chatShouldScrollToBottom({
  required ScrollController scrollController,
  required int previousCount,
  required int newCount,
  required bool force,
}) {
  if (force) return true;
  if (newCount <= previousCount) return false;
  if (!scrollController.hasClients) return true;
  if (previousCount == 0 && newCount > 0) return true;
  final p = scrollController.position;
  final distanceFromBottom = p.maxScrollExtent - p.pixels;
  return distanceFromBottom < 100;
}

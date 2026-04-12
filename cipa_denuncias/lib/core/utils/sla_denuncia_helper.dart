import '../../models/denuncia.dart';
import '../../models/enums.dart';

/// Buckets visuais para fila operacional (ajuste centralizado).
class SlaThresholds {
  const SlaThresholds({
    this.atencaoHorasSemMovimento = 72,
    this.atrasadaDiasIdade = 7,
    this.atrasadaHorasSemMovimentoRecebida = 120,
  });

  /// Sem mudança relevante de [Denuncia.updatedAt] (proxy de movimentação).
  final int atencaoHorasSemMovimento;

  /// Idade desde abertura.
  final int atrasadaDiasIdade;

  /// [StatusDenuncia.recebida] parada há muito tempo.
  final int atrasadaHorasSemMovimentoRecebida;

  static const SlaThresholds padrao = SlaThresholds();
}

enum SlaBucketVisual {
  recente,
  atencao,
  atrasada,
}

extension SlaBucketVisualX on SlaBucketVisual {
  String get labelPt {
    switch (this) {
      case SlaBucketVisual.recente:
        return 'Recente';
      case SlaBucketVisual.atencao:
        return 'Atenção';
      case SlaBucketVisual.atrasada:
        return 'Atrasada';
    }
  }
}

/// SLA visual: tempo desde abertura + “parada” quando [updatedAt] está velho.
SlaBucketVisual slaBucketParaDenuncia(
  Denuncia d, {
  SlaThresholds thresholds = SlaThresholds.padrao,
  DateTime? agora,
}) {
  final now = agora ?? DateTime.now();
  final criada = d.createdAt ?? now;
  final atualizada = d.updatedAt ?? criada;
  final idade = now.difference(criada);
  final semMovimento = now.difference(atualizada);

  final prioridadeAlta = d.prioridade == PrioridadeDenuncia.alta;
  final filaEntrada = d.status == StatusDenuncia.recebida || d.status == StatusDenuncia.triagem;
  if (idade.inDays >= thresholds.atrasadaDiasIdade ||
      (filaEntrada && semMovimento.inHours >= thresholds.atrasadaHorasSemMovimentoRecebida) ||
      (prioridadeAlta && semMovimento.inHours >= 48)) {
    return SlaBucketVisual.atrasada;
  }
  if (semMovimento.inHours >= thresholds.atencaoHorasSemMovimento ||
      (idade.inDays >= 3 && filaEntrada)) {
    return SlaBucketVisual.atencao;
  }
  return SlaBucketVisual.recente;
}

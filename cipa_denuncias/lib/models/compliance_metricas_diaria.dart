import 'package:cloud_firestore/cloud_firestore.dart';

/// Documento `empresas/{empresaId}/compliance_metricas_diarias/{yyyy-mm-dd}`.
class ComplianceMetricasDiaria {
  const ComplianceMetricasDiaria({
    required this.dia,
    required this.criadas,
    required this.porStatusAtual,
    required this.porPrioridadeAtual,
    required this.porCategoriaAtual,
    required this.porUnidadeAtual,
    required this.sumMicrosPrimeiraAnalise,
    required this.nPrimeiraAnalise,
    required this.sumMicrosConclusao,
    required this.nConclusao,
    required this.sumMicrosArquivamento,
    required this.nArquivamento,
    this.sourceVersion,
  });

  final String dia;
  final int criadas;
  final Map<String, int> porStatusAtual;
  final Map<String, int> porPrioridadeAtual;
  final Map<String, int> porCategoriaAtual;
  final Map<String, int> porUnidadeAtual;
  final int sumMicrosPrimeiraAnalise;
  final int nPrimeiraAnalise;
  final int sumMicrosConclusao;
  final int nConclusao;
  final int sumMicrosArquivamento;
  final int nArquivamento;
  final int? sourceVersion;

  static ComplianceMetricasDiaria fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    int mi(dynamic x) {
      if (x is int) return x;
      if (x is num) return x.toInt();
      return 0;
    }

    Map<String, int> mstr(Map<String, dynamic>? raw) {
      if (raw == null) return {};
      return raw.map((k, v) => MapEntry(k, mi(v)));
    }

    return ComplianceMetricasDiaria(
      dia: (d['dia'] as String?)?.trim().isNotEmpty == true ? (d['dia'] as String).trim() : doc.id,
      criadas: mi(d['criadas']),
      porStatusAtual: mstr(d['porStatusAtual'] as Map<String, dynamic>?),
      porPrioridadeAtual: mstr(d['porPrioridadeAtual'] as Map<String, dynamic>?),
      porCategoriaAtual: mstr(d['porCategoriaAtual'] as Map<String, dynamic>?),
      porUnidadeAtual: mstr(d['porUnidadeAtual'] as Map<String, dynamic>?),
      sumMicrosPrimeiraAnalise: mi(d['sumMicrosPrimeiraAnalise']),
      nPrimeiraAnalise: mi(d['nPrimeiraAnalise']),
      sumMicrosConclusao: mi(d['sumMicrosConclusao']),
      nConclusao: mi(d['nConclusao']),
      sumMicrosArquivamento: mi(d['sumMicrosArquivamento']),
      nArquivamento: mi(d['nArquivamento']),
      sourceVersion: d['sourceVersion'] != null ? mi(d['sourceVersion']) : null,
    );
  }
}

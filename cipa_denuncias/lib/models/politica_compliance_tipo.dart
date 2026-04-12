/// Tipos de documento de compliance (valor persistido no Firestore: [firestoreValue]).
enum PoliticaComplianceTipo {
  codigoConduta('codigo_conduta'),
  politicaAntiassedio('politica_antiassedio'),
  politicaEtica('politica_etica'),
  politicaNaoRetaliacao('politica_nao_retaliacao'),
  outro('outro');

  const PoliticaComplianceTipo(this.firestoreValue);

  final String firestoreValue;

  String get labelPt => switch (this) {
        PoliticaComplianceTipo.codigoConduta => 'Código de conduta',
        PoliticaComplianceTipo.politicaAntiassedio => 'Política antiassédio',
        PoliticaComplianceTipo.politicaEtica => 'Política de ética',
        PoliticaComplianceTipo.politicaNaoRetaliacao => 'Política de não retaliação',
        PoliticaComplianceTipo.outro => 'Outro',
      };

  static PoliticaComplianceTipo fromFirestore(String? raw) {
    final s = raw?.trim().toLowerCase() ?? '';
    for (final t in PoliticaComplianceTipo.values) {
      if (t.firestoreValue == s) return t;
    }
    return PoliticaComplianceTipo.outro;
  }
}

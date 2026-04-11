enum TipoDenuncia {
  anonima('anonima'),
  identificada('identificada');

  const TipoDenuncia(this.firestoreValue);
  final String firestoreValue;

  static TipoDenuncia? fromString(String? v) {
    if (v == null) return null;
    for (final e in TipoDenuncia.values) {
      if (e.firestoreValue == v) return e;
    }
    return null;
  }
}

enum CategoriaDenuncia {
  assedio('assedio'),
  seguranca('seguranca'),
  acidente('acidente'),
  epi('epi'),
  conduta('conduta'),
  outro('outro');

  const CategoriaDenuncia(this.firestoreValue);
  final String firestoreValue;

  static CategoriaDenuncia? fromString(String? v) {
    if (v == null) return null;
    for (final e in CategoriaDenuncia.values) {
      if (e.firestoreValue == v) return e;
    }
    return null;
  }

  String get labelPt {
    switch (this) {
      case CategoriaDenuncia.assedio:
        return 'Assédio';
      case CategoriaDenuncia.seguranca:
        return 'Segurança';
      case CategoriaDenuncia.acidente:
        return 'Acidente';
      case CategoriaDenuncia.epi:
        return 'EPI';
      case CategoriaDenuncia.conduta:
        return 'Conduta';
      case CategoriaDenuncia.outro:
        return 'Outro';
    }
  }
}

enum PrioridadeDenuncia {
  baixa('baixa'),
  media('media'),
  alta('alta');

  const PrioridadeDenuncia(this.firestoreValue);
  final String firestoreValue;

  static PrioridadeDenuncia? fromString(String? v) {
    if (v == null) return null;
    for (final e in PrioridadeDenuncia.values) {
      if (e.firestoreValue == v) return e;
    }
    return null;
  }

  String get labelPt {
    switch (this) {
      case PrioridadeDenuncia.baixa:
        return 'Baixa';
      case PrioridadeDenuncia.media:
        return 'Média';
      case PrioridadeDenuncia.alta:
        return 'Alta';
    }
  }
}

enum StatusDenuncia {
  recebida('recebida'),
  emAnalise('em_analise'),
  resolvida('resolvida'),
  arquivada('arquivada');

  const StatusDenuncia(this.firestoreValue);
  final String firestoreValue;

  static StatusDenuncia? fromString(String? v) {
    if (v == null) return null;
    for (final e in StatusDenuncia.values) {
      if (e.firestoreValue == v) return e;
    }
    return null;
  }

  String get labelPt {
    switch (this) {
      case StatusDenuncia.recebida:
        return 'Recebida';
      case StatusDenuncia.emAnalise:
        return 'Em análise';
      case StatusDenuncia.resolvida:
        return 'Resolvida';
      case StatusDenuncia.arquivada:
        return 'Arquivada';
    }
  }
}

enum NotificacaoWhatsappStatus {
  pendente('pendente'),
  enviado('enviado'),
  erro('erro'),
  reprocessando('reprocessando');

  const NotificacaoWhatsappStatus(this.firestoreValue);
  final String firestoreValue;
}

enum AdminRole {
  admin('admin'),
  /// Pode alterar status, prioridade, notas e tratamento (não configura integrações/empresa).
  operador('operador'),
  leitor('leitor');

  const AdminRole(this.firestoreValue);
  final String firestoreValue;

  static AdminRole? fromString(String? v) {
    if (v == null) return null;
    for (final e in AdminRole.values) {
      if (e.firestoreValue == v) return e;
    }
    return null;
  }
}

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
  triagem('triagem'),
  emAnalise('em_analise'),
  emInvestigacao('em_investigacao'),
  aguardandoDecisao('aguardando_decisao'),
  concluida('concluida'),
  /// Legado — preferir [concluida] para novos fluxos.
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

  /// Ciclo ainda em tratamento (não encerrado nem arquivado).
  bool get isAbertaCompliance {
    return this != StatusDenuncia.concluida &&
        this != StatusDenuncia.resolvida &&
        this != StatusDenuncia.arquivada;
  }

  String get labelPt {
    switch (this) {
      case StatusDenuncia.recebida:
        return 'Recebida';
      case StatusDenuncia.triagem:
        return 'Triagem';
      case StatusDenuncia.emAnalise:
        return 'Em análise';
      case StatusDenuncia.emInvestigacao:
        return 'Em investigação';
      case StatusDenuncia.aguardandoDecisao:
        return 'Aguardando decisão';
      case StatusDenuncia.concluida:
        return 'Concluída';
      case StatusDenuncia.resolvida:
        return 'Resolvida (legado)';
      case StatusDenuncia.arquivada:
        return 'Arquivada';
    }
  }
}

/// Classificação de risco (governança) — valores estáveis no Firestore.
enum ClassificacaoRiscoCompliance {
  naoDefinido(''),
  baixa('baixa'),
  media('media'),
  alta('alta'),
  critica('critica');

  const ClassificacaoRiscoCompliance(this.firestoreValue);
  final String firestoreValue;

  static ClassificacaoRiscoCompliance fromString(String? v) {
    if (v == null || v.isEmpty) return ClassificacaoRiscoCompliance.naoDefinido;
    for (final e in ClassificacaoRiscoCompliance.values) {
      if (e.firestoreValue == v) return e;
    }
    return ClassificacaoRiscoCompliance.naoDefinido;
  }

  String get labelPt {
    switch (this) {
      case ClassificacaoRiscoCompliance.naoDefinido:
        return 'Não definido';
      case ClassificacaoRiscoCompliance.baixa:
        return 'Baixa';
      case ClassificacaoRiscoCompliance.media:
        return 'Média';
      case ClassificacaoRiscoCompliance.alta:
        return 'Alta';
      case ClassificacaoRiscoCompliance.critica:
        return 'Crítica';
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

/// Decisão colegiada objetiva (P1b) — valores estáveis no Firestore.
enum TipoDecisaoColegiado {
  naoDefinido(''),
  procedente('procedente'),
  improcedente('improcedente'),
  inconclusiva('inconclusiva'),
  arquivadaFaltaEvidencia('arquivada_falta_evidencia'),
  medidaAdministrativaAplicada('medida_administrativa_aplicada'),
  outro('outro');

  const TipoDecisaoColegiado(this.firestoreValue);
  final String firestoreValue;

  static TipoDecisaoColegiado fromString(String? v) {
    if (v == null || v.isEmpty) return TipoDecisaoColegiado.naoDefinido;
    for (final e in TipoDecisaoColegiado.values) {
      if (e.firestoreValue == v) return e;
    }
    return TipoDecisaoColegiado.naoDefinido;
  }

  String get labelPt {
    switch (this) {
      case TipoDecisaoColegiado.naoDefinido:
        return 'Não definido';
      case TipoDecisaoColegiado.procedente:
        return 'Procedente';
      case TipoDecisaoColegiado.improcedente:
        return 'Improcedente';
      case TipoDecisaoColegiado.inconclusiva:
        return 'Inconclusiva';
      case TipoDecisaoColegiado.arquivadaFaltaEvidencia:
        return 'Arquivada por falta de evidência';
      case TipoDecisaoColegiado.medidaAdministrativaAplicada:
        return 'Medida administrativa aplicada';
      case TipoDecisaoColegiado.outro:
        return 'Outro';
    }
  }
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

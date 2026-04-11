import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/date_utils.dart';
import 'saas_billing.dart';

class Empresa {
  /// [copyWith] dos campos de IA: distingue “não alterar” de `null` explícito.
  static const Object _keepPsicoIa = Object();

  const Empresa({
    required this.id,
    required this.nome,
    required this.slug,
    required this.whatsapp,
    this.whatsappNotificacaoDenuncias = const [],
    this.whatsappNotificacaoPsico = const [],
    this.emailsNotificacaoDenuncias = const [],
    this.emailsNotificacaoPsico = const [],
    this.publicBaseUrlForEmails,
    this.logoUrl,
    required this.ativo,
    this.mensagemAcolhimento,
    required this.permitirAnonima,
    required this.permitirIdentificada,
    this.templateWhatsappAlerta,
    this.setorUnidade,
    this.createdAt,
    this.updatedAt,
    this.nomeFantasia,
    this.corPrimariaHex,
    this.corSecundariaHex,
    this.rodapeTexto,
    this.politicaPrivacidadeUrl,
    this.consentimentoTexto,
    this.retencaoTexto,
    this.psicoPrazoRespostaHoras,
    this.psicoTextoBoasVindas,
    this.psicoIaHabilitado = true,
    this.psicoIaPromptSistema,
    this.psicoIaModelo,
    this.psicoIaTemperatura,
    this.saasBilling,
    this.whatsappCloudApiConfigurado = false,
    this.whatsappCloudApiAtualizadoEm,
  });

  /// Máximo de números por tipo (E.164, só dígitos ou com formatação).
  static const int maxNumerosDenuncias = 5;
  static const int maxNumerosPsico = 5;

  /// E-mails autorizados para alertas (Cloud Functions + SMTP).
  static const int maxEmailsNotificacaoDenuncias = 5;
  static const int maxEmailsNotificacaoPsico = 3;

  final String id;
  final String nome;
  final String slug;
  final String whatsapp;

  /// Até [maxNumerosDenuncias] números para alertas de **denúncia**. Se vazio, usa [whatsapp].
  final List<String> whatsappNotificacaoDenuncias;

  /// Até [maxNumerosPsico] números só para **apoio psicológico** (nova sessão / atendimento).
  final List<String> whatsappNotificacaoPsico;

  /// Até [maxEmailsNotificacaoDenuncias] e-mails — prévia da denúncia + link do painel.
  final List<String> emailsNotificacaoDenuncias;

  /// Até [maxEmailsNotificacaoPsico] e-mails — nova sessão e mensagens do chat humano.
  final List<String> emailsNotificacaoPsico;

  /// Se preenchido, usado nos links dos e-mails em vez do segredo `PUBLIC_APP_BASE_URL` das Functions.
  final String? publicBaseUrlForEmails;
  final String? logoUrl;
  final bool ativo;
  final String? mensagemAcolhimento;
  final bool permitirAnonima;
  final bool permitirIdentificada;
  final String? templateWhatsappAlerta;
  final String? setorUnidade;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Exibição no canal público; se vazio, usa [nome].
  final String? nomeFantasia;
  final String? corPrimariaHex;
  final String? corSecundariaHex;
  final String? rodapeTexto;
  final String? politicaPrivacidadeUrl;
  final String? consentimentoTexto;
  final String? retencaoTexto;

  /// Prazo indicativo de resposta humana no chat (horas). Null ou ≤0 → usa 48 nas mensagens padrão.
  final int? psicoPrazoRespostaHoras;

  /// Texto inicial automático no chat (opcional). Se vazio, o backend usa texto padrão com prazo.
  final String? psicoTextoBoasVindas;

  /// Se true, o canal público pode exibir a aba de apoio com IA (requer chave Gemini no backend).
  final bool psicoIaHabilitado;

  /// Instruções de sistema enviadas ao Gemini. Vazio → padrão do backend.
  final String? psicoIaPromptSistema;

  /// ID do modelo Gemini, ex.: `gemini-2.5-flash`. Vazio → padrão do backend.
  final String? psicoIaModelo;

  /// Temperatura 0–2. Null → 0,65 no backend.
  final double? psicoIaTemperatura;

  /// Assinatura SaaS MasterPalm (Cloud Functions). Não confundir com integração MP do tenant.
  final SaasBilling? saasBilling;

  /// Indica se há credenciais da WhatsApp Cloud API salvas em `integracao_whatsapp/config` (só backend).
  final bool whatsappCloudApiConfigurado;

  /// Quando as credenciais WhatsApp da empresa foram atualizadas (metadado; token não fica no app).
  final DateTime? whatsappCloudApiAtualizadoEm;

  int get psicoPrazoRespostaHorasEfetivo {
    final h = psicoPrazoRespostaHoras;
    if (h == null || h <= 0) return 48;
    if (h > 168) return 168;
    return h;
  }

  String get nomeExibicaoPublico => (nomeFantasia != null && nomeFantasia!.trim().isNotEmpty) ? nomeFantasia!.trim() : nome;

  factory Empresa.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return Empresa(
      id: doc.id,
      nome: d['nome'] as String? ?? '',
      slug: d['slug'] as String? ?? '',
      whatsapp: d['whatsapp'] as String? ?? '',
      whatsappNotificacaoDenuncias: _parseStringList(d['whatsappNotificacaoDenuncias'], maxNumerosDenuncias),
      whatsappNotificacaoPsico: _parseStringList(d['whatsappNotificacaoPsico'], maxNumerosPsico),
      emailsNotificacaoDenuncias: _parseStringList(d['emailsNotificacaoDenuncias'], maxEmailsNotificacaoDenuncias),
      emailsNotificacaoPsico: _parseStringList(d['emailsNotificacaoPsico'], maxEmailsNotificacaoPsico),
      publicBaseUrlForEmails: d['publicBaseUrlForEmails'] as String?,
      logoUrl: d['logoUrl'] as String?,
      ativo: d['ativo'] as bool? ?? false,
      mensagemAcolhimento: d['mensagemAcolhimento'] as String?,
      permitirAnonima: d['permitirAnonima'] as bool? ?? true,
      permitirIdentificada: d['permitirIdentificada'] as bool? ?? true,
      templateWhatsappAlerta: d['templateWhatsappAlerta'] as String?,
      setorUnidade: d['setorUnidade'] as String?,
      createdAt: timestampToDateTime(d['createdAt']),
      updatedAt: timestampToDateTime(d['updatedAt']),
      nomeFantasia: d['nomeFantasia'] as String?,
      corPrimariaHex: d['corPrimariaHex'] as String?,
      corSecundariaHex: d['corSecundariaHex'] as String?,
      rodapeTexto: d['rodapeTexto'] as String?,
      politicaPrivacidadeUrl: d['politicaPrivacidadeUrl'] as String?,
      consentimentoTexto: d['consentimentoTexto'] as String?,
      retencaoTexto: d['retencaoTexto'] as String?,
      psicoPrazoRespostaHoras: (d['psicoPrazoRespostaHoras'] as num?)?.toInt(),
      psicoTextoBoasVindas: d['psicoTextoBoasVindas'] as String?,
      psicoIaHabilitado: d['psicoIaHabilitado'] as bool? ?? true,
      psicoIaPromptSistema: d['psicoIaPromptSistema'] as String?,
      psicoIaModelo: d['psicoIaModelo'] as String?,
      psicoIaTemperatura: (d['psicoIaTemperatura'] as num?)?.toDouble(),
      saasBilling: SaasBilling.fromMap(d['saasBilling']),
      whatsappCloudApiConfigurado: d['whatsappCloudApiConfigurado'] as bool? ?? false,
      whatsappCloudApiAtualizadoEm: timestampToDateTime(d['whatsappCloudApiAtualizadoEm']),
    );
  }

  static List<String> _parseStringList(dynamic raw, int max) {
    if (raw is! List) return [];
    final out = <String>[];
    for (final e in raw) {
      final s = e.toString().trim();
      if (s.isEmpty) continue;
      out.add(s);
      if (out.length >= max) break;
    }
    return out;
  }

  Map<String, dynamic> toCreateMap() {
    return {
      'nome': nome,
      'slug': slug,
      'whatsapp': whatsapp,
      'whatsappNotificacaoDenuncias': whatsappNotificacaoDenuncias,
      'whatsappNotificacaoPsico': whatsappNotificacaoPsico,
      'emailsNotificacaoDenuncias': emailsNotificacaoDenuncias,
      'emailsNotificacaoPsico': emailsNotificacaoPsico,
      'publicBaseUrlForEmails': publicBaseUrlForEmails,
      'logoUrl': logoUrl,
      'ativo': ativo,
      'mensagemAcolhimento': mensagemAcolhimento,
      'permitirAnonima': permitirAnonima,
      'permitirIdentificada': permitirIdentificada,
      'templateWhatsappAlerta': templateWhatsappAlerta,
      'setorUnidade': setorUnidade,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'nomeFantasia': nomeFantasia,
      'corPrimariaHex': corPrimariaHex,
      'corSecundariaHex': corSecundariaHex,
      'rodapeTexto': rodapeTexto,
      'politicaPrivacidadeUrl': politicaPrivacidadeUrl,
      'consentimentoTexto': consentimentoTexto,
      'retencaoTexto': retencaoTexto,
      'psicoPrazoRespostaHoras': psicoPrazoRespostaHoras,
      'psicoTextoBoasVindas': psicoTextoBoasVindas,
      'psicoIaHabilitado': psicoIaHabilitado,
      'psicoIaPromptSistema': psicoIaPromptSistema,
      'psicoIaModelo': psicoIaModelo,
      'psicoIaTemperatura': psicoIaTemperatura,
    };
  }

  Map<String, dynamic> toUpdateMap() {
    return {
      'nome': nome,
      'slug': slug,
      'whatsapp': whatsapp,
      'whatsappNotificacaoDenuncias': whatsappNotificacaoDenuncias,
      'whatsappNotificacaoPsico': whatsappNotificacaoPsico,
      'emailsNotificacaoDenuncias': emailsNotificacaoDenuncias,
      'emailsNotificacaoPsico': emailsNotificacaoPsico,
      'publicBaseUrlForEmails': publicBaseUrlForEmails,
      'logoUrl': logoUrl,
      'ativo': ativo,
      'mensagemAcolhimento': mensagemAcolhimento,
      'permitirAnonima': permitirAnonima,
      'permitirIdentificada': permitirIdentificada,
      'templateWhatsappAlerta': templateWhatsappAlerta,
      'setorUnidade': setorUnidade,
      'updatedAt': FieldValue.serverTimestamp(),
      'nomeFantasia': nomeFantasia,
      'corPrimariaHex': corPrimariaHex,
      'corSecundariaHex': corSecundariaHex,
      'rodapeTexto': rodapeTexto,
      'politicaPrivacidadeUrl': politicaPrivacidadeUrl,
      'consentimentoTexto': consentimentoTexto,
      'retencaoTexto': retencaoTexto,
      'psicoPrazoRespostaHoras': psicoPrazoRespostaHoras,
      'psicoTextoBoasVindas': psicoTextoBoasVindas,
      'psicoIaHabilitado': psicoIaHabilitado,
      'psicoIaPromptSistema': psicoIaPromptSistema,
      'psicoIaModelo': psicoIaModelo,
      'psicoIaTemperatura': psicoIaTemperatura,
    };
  }

  Empresa copyWith({
    String? nome,
    String? slug,
    String? whatsapp,
    List<String>? whatsappNotificacaoDenuncias,
    List<String>? whatsappNotificacaoPsico,
    List<String>? emailsNotificacaoDenuncias,
    List<String>? emailsNotificacaoPsico,
    String? publicBaseUrlForEmails,
    String? logoUrl,
    bool? ativo,
    String? mensagemAcolhimento,
    bool? permitirAnonima,
    bool? permitirIdentificada,
    String? templateWhatsappAlerta,
    String? setorUnidade,
    String? nomeFantasia,
    String? corPrimariaHex,
    String? corSecundariaHex,
    String? rodapeTexto,
    String? politicaPrivacidadeUrl,
    String? consentimentoTexto,
    String? retencaoTexto,
    int? psicoPrazoRespostaHoras,
    String? psicoTextoBoasVindas,
    bool? psicoIaHabilitado,
    Object? psicoIaPromptSistema = _keepPsicoIa,
    Object? psicoIaModelo = _keepPsicoIa,
    Object? psicoIaTemperatura = _keepPsicoIa,
    Object? saasBilling = _keepPsicoIa,
    bool? whatsappCloudApiConfigurado,
    DateTime? whatsappCloudApiAtualizadoEm,
  }) {
    return Empresa(
      id: id,
      nome: nome ?? this.nome,
      slug: slug ?? this.slug,
      whatsapp: whatsapp ?? this.whatsapp,
      whatsappNotificacaoDenuncias: whatsappNotificacaoDenuncias ?? this.whatsappNotificacaoDenuncias,
      whatsappNotificacaoPsico: whatsappNotificacaoPsico ?? this.whatsappNotificacaoPsico,
      emailsNotificacaoDenuncias: emailsNotificacaoDenuncias ?? this.emailsNotificacaoDenuncias,
      emailsNotificacaoPsico: emailsNotificacaoPsico ?? this.emailsNotificacaoPsico,
      publicBaseUrlForEmails: publicBaseUrlForEmails ?? this.publicBaseUrlForEmails,
      logoUrl: logoUrl ?? this.logoUrl,
      ativo: ativo ?? this.ativo,
      mensagemAcolhimento: mensagemAcolhimento ?? this.mensagemAcolhimento,
      permitirAnonima: permitirAnonima ?? this.permitirAnonima,
      permitirIdentificada: permitirIdentificada ?? this.permitirIdentificada,
      templateWhatsappAlerta: templateWhatsappAlerta ?? this.templateWhatsappAlerta,
      setorUnidade: setorUnidade ?? this.setorUnidade,
      createdAt: createdAt,
      updatedAt: updatedAt,
      nomeFantasia: nomeFantasia ?? this.nomeFantasia,
      corPrimariaHex: corPrimariaHex ?? this.corPrimariaHex,
      corSecundariaHex: corSecundariaHex ?? this.corSecundariaHex,
      rodapeTexto: rodapeTexto ?? this.rodapeTexto,
      politicaPrivacidadeUrl: politicaPrivacidadeUrl ?? this.politicaPrivacidadeUrl,
      consentimentoTexto: consentimentoTexto ?? this.consentimentoTexto,
      retencaoTexto: retencaoTexto ?? this.retencaoTexto,
      psicoPrazoRespostaHoras: psicoPrazoRespostaHoras ?? this.psicoPrazoRespostaHoras,
      psicoTextoBoasVindas: psicoTextoBoasVindas ?? this.psicoTextoBoasVindas,
      psicoIaHabilitado: psicoIaHabilitado ?? this.psicoIaHabilitado,
      psicoIaPromptSistema: identical(psicoIaPromptSistema, _keepPsicoIa)
          ? this.psicoIaPromptSistema
          : psicoIaPromptSistema as String?,
      psicoIaModelo:
          identical(psicoIaModelo, _keepPsicoIa) ? this.psicoIaModelo : psicoIaModelo as String?,
      psicoIaTemperatura: identical(psicoIaTemperatura, _keepPsicoIa)
          ? this.psicoIaTemperatura
          : psicoIaTemperatura as double?,
      saasBilling: identical(saasBilling, _keepPsicoIa) ? this.saasBilling : saasBilling as SaasBilling?,
      whatsappCloudApiConfigurado: whatsappCloudApiConfigurado ?? this.whatsappCloudApiConfigurado,
      whatsappCloudApiAtualizadoEm: whatsappCloudApiAtualizadoEm ?? this.whatsappCloudApiAtualizadoEm,
    );
  }
}

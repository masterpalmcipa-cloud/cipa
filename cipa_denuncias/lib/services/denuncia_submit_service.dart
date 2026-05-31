import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';

import '../core/constants/app_constants.dart';
import '../core/errors/app_exception.dart';
import '../core/utils/pin_acompanhamento_utils.dart';
import '../core/utils/protocol_generator.dart';
import '../models/denuncia.dart';
import '../models/empresa.dart';
import '../models/enums.dart';
import '../repositories/denuncia_repository.dart';
import 'denuncia_anexo_upload_service.dart';

class DenunciaSubmitPayload {
  const DenunciaSubmitPayload({
    required this.tipo,
    required this.categoria,
    required this.prioridade,
    this.local,
    required this.mensagem,
    this.nome,
    this.telefone,
    this.email,
    /// Opcional em denúncia anônima (contato para retorno, sem obrigar identificação).
    this.emailContatoOpcional,
    this.imagemBytes,
    this.imagemContentType,
    this.imagemExtensao,
    required this.consentimento,
    this.unidadeId,
    this.unidadeNome,
    this.consentimentoResumo,
  });

  final TipoDenuncia tipo;
  final CategoriaDenuncia categoria;
  final PrioridadeDenuncia prioridade;
  final String? local;
  final String mensagem;
  final String? nome;
  final String? telefone;
  final String? email;
  final String? emailContatoOpcional;
  final Uint8List? imagemBytes;
  final String? imagemContentType;
  final String? imagemExtensao;
  final bool consentimento;
  final String? unidadeId;
  final String? unidadeNome;
  /// Texto curto persistido na denúncia (LGPD).
  final String? consentimentoResumo;
}

class DenunciaSubmitResult {
  const DenunciaSubmitResult({
    required this.protocolo,
    required this.denunciaId,
    required this.pinAcompanhamento,
  });

  final String protocolo;
  final String denunciaId;
  /// Exibido uma vez na tela de sucesso; não é persistido em texto claro.
  final String pinAcompanhamento;
}

/// Orquestra validação, protocolo, imagem e persistência (regras fora da UI).
class DenunciaSubmitService {
  DenunciaSubmitService(
    this._denunciaRepo,
    this._anexoUpload,
    this._functions,
  );

  final DenunciaRepository _denunciaRepo;
  final DenunciaAnexoUploadService _anexoUpload;
  final FirebaseFunctions _functions;

  Future<DenunciaSubmitResult> enviar({
    required Empresa empresa,
    required DenunciaSubmitPayload payload,
  }) async {
    if (!payload.consentimento) {
      throw const AppException('É necessário aceitar o termo de ciência.');
    }
    if (payload.mensagem.trim().length < 10) {
      throw const AppException('Descreva a denúncia com pelo menos 10 caracteres.');
    }
    if (payload.tipo == TipoDenuncia.anonima && !empresa.permitirAnonima) {
      throw const AppException('Esta empresa não aceita denúncia anônima.');
    }
    if (payload.tipo == TipoDenuncia.identificada && !empresa.permitirIdentificada) {
      throw const AppException('Esta empresa não aceita denúncia identificada.');
    }
    if (payload.tipo == TipoDenuncia.identificada) {
      if ((payload.nome ?? '').trim().isEmpty) {
        throw const AppException('Informe seu nome.');
      }
      if ((payload.telefone ?? '').trim().isEmpty) {
        throw const AppException('Informe seu telefone.');
      }
    }

    final emailAnonOpcional = payload.tipo == TipoDenuncia.anonima
        ? (payload.emailContatoOpcional == null || payload.emailContatoOpcional!.trim().isEmpty
            ? null
            : payload.emailContatoOpcional!.trim())
        : null;
    if (emailAnonOpcional != null) {
      final ok = RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(emailAnonOpcional);
      if (!ok) throw const AppException('E-mail de contato opcional inválido.');
    }

    try {
      await _functions.httpsCallable('verificarLimiteDenunciaPublica').call(<String, dynamic>{
        'empresaId': empresa.id,
        'empresaSlug': empresa.slug,
      });
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'resource-exhausted') {
        throw AppException(e.message ?? 'Muitas denúncias em pouco tempo. Tente mais tarde.');
      }
    }

    // Não chamar getByProtocolo: o canal público não tem leitura em `denuncias` (firestore.rules).
    final protocolo = gerarProtocoloSugerido();
    final pinAcompanhamento = gerarPinAcompanhamentoNumerico();
    final pinSalt = gerarPinSaltHex();
    final pinHash = hashPinAcompanhamento(pinAcompanhamento, pinSalt);

    final denuncia = Denuncia(
      id: '',
      empresaId: empresa.id,
      empresaSlug: empresa.slug,
      protocolo: protocolo,
      tipo: payload.tipo,
      nome: payload.tipo == TipoDenuncia.identificada ? payload.nome?.trim() : null,
      telefone: payload.tipo == TipoDenuncia.identificada ? payload.telefone?.trim() : null,
      email: payload.tipo == TipoDenuncia.identificada ? payload.email?.trim() : null,
      emailContatoOpcional: emailAnonOpcional,
      categoria: payload.categoria,
      prioridade: payload.prioridade,
      local: (payload.local == null || payload.local!.trim().isEmpty) ? null : payload.local!.trim(),
      mensagem: payload.mensagem.trim(),
      imagemUrl: null,
      status: StatusDenuncia.recebida,
      observacaoInterna: null,
      origemQr: AppConstants.origemQr,
      notificacaoWhatsappStatus: NotificacaoWhatsappStatus.pendente.firestoreValue,
      notificacaoWhatsappErro: null,
      pinSalt: pinSalt,
      pinHash: pinHash,
      resumoPublico: null,
      unidadeId: payload.unidadeId,
      unidadeNome: payload.unidadeNome,
      consentimentoResumo: payload.consentimentoResumo,
      consentimentoAceitoEm: null,
    );

    final id = await _denunciaRepo.create(denuncia);

    if (payload.imagemBytes != null &&
        payload.imagemContentType != null &&
        payload.imagemExtensao != null) {
      if (!AppConstants.allowedImageMime.contains(payload.imagemContentType)) {
        throw const AppException('Tipo de arquivo não permitido. Use JPG, PNG ou WebP.');
      }
      await _anexoUpload.uploadViaCallables(
        denunciaId: id,
        fileExtension: payload.imagemExtensao!,
        bytes: payload.imagemBytes!,
      );
      // imagemUrl: gravada no Firestore por confirmarUploadAnexoDenuncia (Admin), sem patch público.
    }

    return DenunciaSubmitResult(
      protocolo: protocolo,
      denunciaId: id,
      pinAcompanhamento: pinAcompanhamento,
    );
  }
}

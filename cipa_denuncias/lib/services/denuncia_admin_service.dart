import '../models/denuncia.dart';
import '../models/denuncia_historico.dart';
import '../models/enums.dart';
import '../models/participante_comite.dart';
import '../repositories/denuncia_historico_repository.dart';
import '../repositories/denuncia_repository.dart';

class DenunciaAdminService {
  DenunciaAdminService(
    this._denuncias,
    this._historico,
  );

  final DenunciaRepository _denuncias;
  final DenunciaHistoricoRepository _historico;

  Future<void> alterarStatus({
    required Denuncia atual,
    required StatusDenuncia novo,
    required String uid,
    String? observacao,
    required String? observacaoInterna,
  }) async {
    final etapas = Map<String, DateTime>.from(atual.etapasStatusEm ?? {});
    etapas[novo.firestoreValue] = DateTime.now();
    await _denuncias.updateStatusAndObservacao(
      id: atual.id,
      status: novo,
      observacaoInterna: observacaoInterna,
      etapasStatusEm: etapas,
    );
    await _historico.add(
      DenunciaHistorico(
        id: '',
        denunciaId: atual.id,
        statusAnterior: atual.status.firestoreValue,
        novoStatus: novo.firestoreValue,
        observacao: observacao,
        alteradoPor: uid,
        tipoEvento: HistoricoDenunciaTipo.mudancaStatus,
      ),
    );
  }

  Future<void> registrarAndamento({
    required Denuncia atual,
    required String uid,
    required String texto,
  }) async {
    await _historico.add(
      DenunciaHistorico(
        id: '',
        denunciaId: atual.id,
        statusAnterior: atual.status.firestoreValue,
        novoStatus: atual.status.firestoreValue,
        observacao: texto,
        alteradoPor: uid,
        tipoEvento: HistoricoDenunciaTipo.andamento,
      ),
    );
  }

  Future<void> alterarPrioridade({
    required Denuncia atual,
    required PrioridadeDenuncia novo,
    required String uid,
    String? observacao,
  }) async {
    if (atual.prioridade == novo) return;
    await _denuncias.updatePrioridade(id: atual.id, prioridade: novo);
    await _historico.add(
      DenunciaHistorico(
        id: '',
        denunciaId: atual.id,
        statusAnterior: atual.status.firestoreValue,
        novoStatus: atual.status.firestoreValue,
        observacao: observacao,
        alteradoPor: uid,
        tipoEvento: HistoricoDenunciaTipo.mudancaPrioridade,
        prioridadeAnterior: atual.prioridade.firestoreValue,
        prioridadeNova: novo.firestoreValue,
      ),
    );
  }

  Future<void> atualizarObservacaoInterna({
    required String denunciaId,
    required String? observacaoInterna,
  }) async {
    await _denuncias.updateObservacaoInterna(denunciaId, observacaoInterna);
  }

  /// Campos de governança + comitê/decisão (P1b), sem mudança de status. Trilha em [DenunciaHistorico].
  Future<void> salvarPainelCompliance({
    required Denuncia atual,
    required String uid,
    String? responsavelAtribuicao,
    required ClassificacaoRiscoCompliance risco,
    String? decisaoFinal,
    String? motivoEncerramento,
    String? parecerFinal,
    TipoDecisaoColegiado tipoDecisao = TipoDecisaoColegiado.naoDefinido,
    List<ParticipanteComiteRef> participantesComite = const [],
    String? formalizadoPorNome,
  }) async {
    final riscoStr = risco == ClassificacaoRiscoCompliance.naoDefinido ? null : risco.firestoreValue;
    final res = responsavelAtribuicao?.trim();
    final dec = decisaoFinal?.trim();
    final mot = motivoEncerramento?.trim();
    final par = parecerFinal?.trim();

    final tipoStr = tipoDecisao == TipoDecisaoColegiado.naoDefinido ? null : tipoDecisao.firestoreValue;

    final resIgual = (atual.responsavelAtribuicao ?? '').trim() == (res ?? '');
    final riscoIgual = (atual.complianceRisco ?? '') == (riscoStr ?? '');
    final decIgual = (atual.decisaoFinal ?? '').trim() == (dec ?? '');
    final motIgual = (atual.motivoEncerramento ?? '').trim() == (mot ?? '');
    final parIgual = (atual.parecerFinal ?? '').trim() == (par ?? '');
    final tipoIgual = (atual.tipoDecisaoColegiado ?? '') == (tipoStr ?? '');
    final partIgual = _participantesIguais(atual.participantesComite, participantesComite);

    final mudouBlocoDecisao = !parIgual || !tipoIgual || !decIgual;

    var decisaoEm = atual.decisaoEm;
    var decididoPor = atual.decididoPor;
    var decididoPorNome = atual.decididoPorNome;

    if (mudouBlocoDecisao) {
      decisaoEm = DateTime.now();
      decididoPor = uid;
      final fn = formalizadoPorNome?.trim();
      decididoPorNome = (fn == null || fn.isEmpty) ? null : fn;
    }

    if (resIgual && riscoIgual && decIgual && motIgual && parIgual && tipoIgual && partIgual) {
      return;
    }

    await _denuncias.updatePainelCompliance(
      id: atual.id,
      responsavelAtribuicao: res?.isEmpty ?? true ? null : res,
      complianceRisco: riscoStr,
      decisaoFinal: dec?.isEmpty ?? true ? null : dec,
      motivoEncerramento: mot?.isEmpty ?? true ? null : mot,
      parecerFinal: par?.isEmpty ?? true ? null : par,
      tipoDecisaoColegiado: tipoStr,
      participantesComite: participantesComite,
      decisaoEm: decisaoEm,
      decididoPor: decididoPor,
      decididoPorNome: decididoPorNome,
    );

    final partes = <String>[];
    if (!resIgual) {
      partes.add((res ?? '').isNotEmpty ? 'Responsável: $res' : 'Responsável removido');
    }
    if (!riscoIgual) {
      partes.add(
        riscoStr != null
            ? 'Risco: ${ClassificacaoRiscoCompliance.fromString(riscoStr).labelPt}'
            : 'Risco: (não definido)',
      );
    }
    if (!parIgual) {
      partes.add((par ?? '').isNotEmpty ? 'Parecer final atualizado' : 'Parecer final removido');
    }
    if (!tipoIgual) {
      partes.add(
        tipoStr != null
            ? 'Tipo de decisão: ${TipoDecisaoColegiado.fromString(tipoStr).labelPt}'
            : 'Tipo de decisão: (não definido)',
      );
    }
    if (!decIgual) {
      partes.add((dec ?? '').isNotEmpty ? 'Complemento da decisão (texto) atualizado' : 'Complemento da decisão removido');
    }
    if (!partIgual) {
      partes.add(
        participantesComite.isEmpty
            ? 'Participantes do comitê removidos'
            : 'Participantes: ${participantesComite.map((p) => p.nome.isNotEmpty ? p.nome : p.uid).join(', ')}',
      );
    }
    if (!motIgual) {
      partes.add((mot ?? '').isNotEmpty ? 'Motivo encerramento: $mot' : 'Motivo encerramento removido');
    }
    if (mudouBlocoDecisao && decisaoEm != null) {
      partes.add('Formalização da decisão registrada neste salvamento');
    }

    final texto = partes.isEmpty ? 'Campos de governança atualizados.' : partes.join(' · ');

    await _historico.add(
      DenunciaHistorico(
        id: '',
        denunciaId: atual.id,
        statusAnterior: atual.status.firestoreValue,
        novoStatus: atual.status.firestoreValue,
        observacao: texto,
        alteradoPor: uid,
        tipoEvento: HistoricoDenunciaTipo.mudancaGovernanca,
      ),
    );
  }

  bool _participantesIguais(List<ParticipanteComiteRef> a, List<ParticipanteComiteRef> b) {
    if (a.length != b.length) return false;
    final aa = [...a]..sort((x, y) => x.uid.compareTo(y.uid));
    final bb = [...b]..sort((x, y) => x.uid.compareTo(y.uid));
    for (var i = 0; i < aa.length; i++) {
      if (aa[i].uid != bb[i].uid || aa[i].nome != bb[i].nome) return false;
    }
    return true;
  }

  Future<void> arquivar({
    required Denuncia atual,
    required String uid,
    required String? observacaoInterna,
  }) async {
    await alterarStatus(
      atual: atual,
      novo: StatusDenuncia.arquivada,
      uid: uid,
      observacao: 'Arquivada pelo painel.',
      observacaoInterna: observacaoInterna,
    );
  }
}

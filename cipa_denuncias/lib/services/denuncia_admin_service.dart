import '../models/denuncia.dart';
import '../models/denuncia_historico.dart';
import '../models/enums.dart';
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

  /// Campos de governança (sem mudança de status). Registra trilha em [DenunciaHistorico].
  Future<void> salvarPainelCompliance({
    required Denuncia atual,
    required String uid,
    String? responsavelAtribuicao,
    required ClassificacaoRiscoCompliance risco,
    String? decisaoFinal,
    String? motivoEncerramento,
  }) async {
    final riscoStr = risco == ClassificacaoRiscoCompliance.naoDefinido ? null : risco.firestoreValue;
    final res = responsavelAtribuicao?.trim();
    final dec = decisaoFinal?.trim();
    final mot = motivoEncerramento?.trim();

    final resIgual = (atual.responsavelAtribuicao ?? '').trim() == (res ?? '');
    final riscoIgual = (atual.complianceRisco ?? '') == (riscoStr ?? '');
    final decIgual = (atual.decisaoFinal ?? '').trim() == (dec ?? '');
    final motIgual = (atual.motivoEncerramento ?? '').trim() == (mot ?? '');
    if (resIgual && riscoIgual && decIgual && motIgual) {
      return;
    }

    await _denuncias.updatePainelCompliance(
      id: atual.id,
      responsavelAtribuicao: res?.isEmpty ?? true ? null : res,
      complianceRisco: riscoStr,
      decisaoFinal: dec?.isEmpty ?? true ? null : dec,
      motivoEncerramento: mot?.isEmpty ?? true ? null : mot,
    );

    final partes = <String>[];
    if ((res ?? '').isNotEmpty) partes.add('Responsável: $res');
    if (riscoStr != null) partes.add('Risco: ${ClassificacaoRiscoCompliance.fromString(riscoStr).labelPt}');
    if ((dec ?? '').isNotEmpty) partes.add('Decisão/parecer: $dec');
    if ((mot ?? '').isNotEmpty) partes.add('Motivo encerramento: $mot');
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

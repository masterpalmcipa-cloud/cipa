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
    await _denuncias.updateStatusAndObservacao(
      id: atual.id,
      status: novo,
      observacaoInterna: observacaoInterna,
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

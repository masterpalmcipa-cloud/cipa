import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/file_download.dart';
import '../../core/utils/sla_denuncia_helper.dart';
import '../../models/denuncia.dart';
import '../../models/denuncia_historico.dart';
import '../../models/participante_comite.dart';
import '../../models/denuncia_nota_interna.dart';
import '../../models/enums.dart';
import '../../models/log_envio.dart';
import '../../providers/providers.dart';
import '../../services/denuncia_export_service.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/loading_view.dart';
import '../../widgets/common/priority_badge.dart';
import '../../widgets/common/web_safe_network_image.dart';
import '../../widgets/common/sla_bucket_chip.dart';
import '../../widgets/common/status_chip.dart';
import '../../widgets/common/user_facing_async_error.dart';
import 'package:printing/printing.dart';

final _denunciaOnceProvider = FutureProvider.autoDispose.family<Denuncia?, String>((ref, id) {
  return ref.read(denunciaRepositoryProvider).getById(id);
});

final _historicoProvider = StreamProvider.autoDispose.family<List<DenunciaHistorico>, String>((ref, id) {
  return ref.read(denunciaHistoricoRepositoryProvider).streamByDenuncia(id);
});

final _logsProvider = StreamProvider.autoDispose.family<List<LogEnvio>, String>((ref, id) {
  return ref.read(logEnvioRepositoryProvider).streamByDenuncia(id);
});

final _notasInternasProvider = StreamProvider.autoDispose.family<List<DenunciaNotaInterna>, String>((ref, id) {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  if (u == null || u.empresaId.isEmpty) return Stream.value(const <DenunciaNotaInterna>[]);
  return ref.read(denunciaNotaInternaRepositoryProvider).streamPorDenuncia(u.empresaId, id);
});

final _empresaNomeParaExportProvider = FutureProvider.autoDispose.family<String?, String>((ref, empresaId) async {
  final e = await ref.read(empresaRepositoryProvider).getById(empresaId);
  return e?.nomeExibicaoPublico ?? e?.nome;
});

class AdminDenunciaDetailScreen extends ConsumerStatefulWidget {
  const AdminDenunciaDetailScreen({super.key, required this.denunciaId});

  final String denunciaId;

  @override
  ConsumerState<AdminDenunciaDetailScreen> createState() => _AdminDenunciaDetailScreenState();
}

class _AdminDenunciaDetailScreenState extends ConsumerState<AdminDenunciaDetailScreen> {
  final _obsCtrl = TextEditingController();
  final _andamentoCtrl = TextEditingController();
  final _novaNotaInternaCtrl = TextEditingController();
  final _govResponsavelCtrl = TextEditingController();
  final _govParecerCtrl = TextEditingController();
  final _govDecisaoCtrl = TextEditingController();
  final _govMotivoCtrl = TextEditingController();
  final _partUidCtrl = TextEditingController();
  final _partNomeCtrl = TextEditingController();
  ClassificacaoRiscoCompliance _govRisco = ClassificacaoRiscoCompliance.naoDefinido;
  TipoDecisaoColegiado _govTipoDecisao = TipoDecisaoColegiado.naoDefinido;
  List<ParticipanteComiteRef> _participantesComite = [];
  bool _obsUsuarioEditou = false;
  String? _obsCarregadaParaId;
  String? _govCarregadaParaId;
  bool _reenviandoWa = false;
  bool _reenviandoEmail = false;

  @override
  void didUpdateWidget(covariant AdminDenunciaDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.denunciaId != widget.denunciaId) {
      _obsUsuarioEditou = false;
      _obsCarregadaParaId = null;
      _govCarregadaParaId = null;
      _obsCtrl.clear();
      _andamentoCtrl.clear();
      _govResponsavelCtrl.clear();
      _govParecerCtrl.clear();
      _govDecisaoCtrl.clear();
      _govMotivoCtrl.clear();
      _partUidCtrl.clear();
      _partNomeCtrl.clear();
      _govRisco = ClassificacaoRiscoCompliance.naoDefinido;
      _govTipoDecisao = TipoDecisaoColegiado.naoDefinido;
      _participantesComite = [];
    }
  }

  @override
  void dispose() {
    _obsCtrl.dispose();
    _andamentoCtrl.dispose();
    _novaNotaInternaCtrl.dispose();
    _govResponsavelCtrl.dispose();
    _govParecerCtrl.dispose();
    _govDecisaoCtrl.dispose();
    _govMotivoCtrl.dispose();
    _partUidCtrl.dispose();
    _partNomeCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(_denunciaOnceProvider(widget.denunciaId));
    ref.invalidate(_logsProvider(widget.denunciaId));
  }

  String _labelWhatsapp(String? s) {
    switch (s) {
      case 'pendente':
        return 'Pendente';
      case 'enviado':
        return 'Enviado';
      case 'erro':
        return 'Erro';
      case 'reprocessando':
        return 'Reprocessando';
      default:
        return s ?? '—';
    }
  }

  bool _whatsappErroSugereRenovarToken(String? erro) {
    if (erro == null || erro.isEmpty) return false;
    final s = erro.toLowerCase();
    return s.contains('expired') ||
        s.contains('access token') ||
        s.contains('oauth') ||
        s.contains('session has expired');
  }

  String _labelEmailNotificacao(String? s) {
    switch (s) {
      case 'enviado':
        return 'Enviado';
      case 'erro':
        return 'Erro';
      case 'omitido':
        return 'Omitido (sem e-mails ou SMTP)';
      case 'pendente':
        return 'Pendente';
      default:
        return s ?? '—';
    }
  }

  /// Valor a persistir no Firestore a partir do campo de observações (alinha com "Salvar observações").
  String? _observacaoInternaParaFirestore() {
    final t = _obsCtrl.text.trim();
    return t.isEmpty ? null : t;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<Denuncia?>>(
      _denunciaOnceProvider(widget.denunciaId),
      (prev, next) {
        next.whenData((d) {
          if (d == null) return;
          if (!_obsUsuarioEditou && _obsCarregadaParaId != d.id) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() {
                _obsCarregadaParaId = d.id;
                _obsCtrl.text = d.observacaoInterna ?? '';
              });
            });
          }
          if (_govCarregadaParaId != d.id) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() {
                _govCarregadaParaId = d.id;
                _govResponsavelCtrl.text = d.responsavelAtribuicao ?? '';
                final temParecerNovo = d.parecerFinal != null && d.parecerFinal!.trim().isNotEmpty;
                _govParecerCtrl.text = temParecerNovo ? d.parecerFinal! : (d.decisaoFinal ?? '');
                _govDecisaoCtrl.text = temParecerNovo ? (d.decisaoFinal ?? '') : '';
                _govMotivoCtrl.text = d.motivoEncerramento ?? '';
                _govRisco = ClassificacaoRiscoCompliance.fromString(d.complianceRisco);
                _govTipoDecisao = TipoDecisaoColegiado.fromString(d.tipoDecisaoColegiado);
                _participantesComite = List<ParticipanteComiteRef>.from(d.participantesComite);
              });
            });
          }
        });
      },
    );

    final dAsync = ref.watch(_denunciaOnceProvider(widget.denunciaId));
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;
    final hist = ref.watch(_historicoProvider(widget.denunciaId));
    final notas = ref.watch(_notasInternasProvider(widget.denunciaId));
    final logs = ref.watch(_logsProvider(widget.denunciaId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalhe da denúncia'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/denuncias'),
        ),
        actions: [
          IconButton(
            tooltip: 'Exportar CSV (esta denúncia)',
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: () async {
              final d = await ref.read(_denunciaOnceProvider(widget.denunciaId).future);
              if (d == null || !context.mounted) return;
              final csv = DenunciaExportService.csvLista([d]);
              await downloadTextFile('denuncia_${d.protocolo}.csv', csv);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('CSV gerado.')));
            },
          ),
          IconButton(
            tooltip: 'Exportar PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () async {
              final d = await ref.read(_denunciaOnceProvider(widget.denunciaId).future);
              if (d == null || !context.mounted) return;
              final hist = ref.read(_historicoProvider(widget.denunciaId)).valueOrNull ?? [];
              final notas = ref.read(_notasInternasProvider(widget.denunciaId)).valueOrNull ?? [];
              final nomeEmp = await ref.read(_empresaNomeParaExportProvider(d.empresaId).future);
              final pdf = await DenunciaExportService.pdfDenunciaIndividual(
                d: d,
                historico: hist,
                notasInternas: notas,
                nomeEmpresa: nomeEmp,
              );
              await Printing.sharePdf(bytes: pdf, filename: 'denuncia_${d.protocolo}.pdf');
            },
          ),
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
      drawer: AdminDrawer(usuario: usuario),
      body: dAsync.when(
        data: (d) {
          if (d == null) {
            return const Center(child: Text('Denúncia não encontrada.'));
          }
          if (usuario != null && !usuario.podeGerenciarEmpresa(d.empresaId)) {
            return const Center(child: Text('Sem permissão para esta denúncia.'));
          }
          final podeEditar = usuario?.podeEditarOperacaoDenuncia ?? false;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    d.protocolo,
                                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                StatusChip(status: d.status),
                                const SizedBox(width: 8),
                                PriorityBadge(prioridade: d.prioridade),
                                const SizedBox(width: 8),
                                SlaBucketChip(bucket: slaBucketParaDenuncia(d)),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _InfoRow(label: 'Empresa', value: d.empresaSlug),
                            if (d.unidadeNome != null && d.unidadeNome!.isNotEmpty)
                              _InfoRow(label: 'Filial', value: d.unidadeNome!),
                            _InfoRow(label: 'Categoria', value: d.categoria.labelPt),
                            _InfoRow(label: 'Tipo', value: d.tipo == TipoDenuncia.anonima ? 'Anônima' : 'Identificada'),
                            if (d.tipo == TipoDenuncia.anonima &&
                                d.emailContatoOpcional != null &&
                                d.emailContatoOpcional!.isNotEmpty)
                              _InfoRow(label: 'E-mail contato (opcional)', value: d.emailContatoOpcional!),
                            if (d.local != null && d.local!.isNotEmpty)
                              _InfoRow(label: 'Local / setor', value: d.local!),
                            _InfoRow(label: 'Registrada em', value: formatDateTimePt(d.createdAt)),
                            _InfoRow(label: 'Atualizada em', value: formatDateTimePt(d.updatedAt)),
                          ],
                        ),
                      ),
                    ),
                    if (d.etapasStatusEm != null && d.etapasStatusEm!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Linha do tempo de status (1ª entrada em cada etapa)',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 8),
                              ..._etapasStatusLinhas(d),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Card(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.chat_outlined, size: 20, color: Theme.of(context).colorScheme.primary),
                                const SizedBox(width: 8),
                                Text(
                                  'Notificação WhatsApp',
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'O envio usa primeiro as credenciais da WhatsApp Cloud API cadastradas pela empresa em '
                              'Configurações; se não estiverem configuradas, o sistema pode usar o segredo global WHATSAPP_* nas Cloud Functions.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    height: 1.35,
                                  ),
                            ),
                            const SizedBox(height: 12),
                            _InfoRow(label: 'Status', value: _labelWhatsapp(d.notificacaoWhatsappStatus)),
                            if (d.notificacaoWhatsappEnviadoEm != null)
                              _InfoRow(
                                label: 'Enviado em',
                                value: formatDateTimePt(d.notificacaoWhatsappEnviadoEm),
                              ),
                            if (d.notificacaoWhatsappErro != null && d.notificacaoWhatsappErro!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  'Detalhe do erro (Meta/API): ${d.notificacaoWhatsappErro}',
                                  style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13),
                                ),
                              ),
                            if (_whatsappErroSugereRenovarToken(d.notificacaoWhatsappErro))
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  'Tokens da Meta expiram. Atualize primeiro o access token (e o Phone number ID, se mudou) '
                                  'em Configurações → WhatsApp Cloud API, para a empresa desta denúncia — a cobrança fica na conta WhatsApp Business (WABA) da empresa na Meta. '
                                  'Se a empresa não usa integração própria, atualize o segredo WHATSAPP_TOKEN (Secret Manager), '
                                  'faça deploy das functions e use “Reenviar alerta WhatsApp”.',
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    fontSize: 12,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _reenviandoWa || !podeEditar
                                  ? null
                                  : () async {
                                      setState(() => _reenviandoWa = true);
                                      try {
                                        await ref.read(denunciaNotificationServiceProvider).reenviarAlertaWhatsapp(
                                              denunciaId: d.id,
                                              force: true,
                                            );
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Solicitação de reenvio enviada.')),
                                        );
                                        await _refresh();
                                      } on AppException catch (e) {
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text(e.message)),
                                        );
                                      } finally {
                                        if (mounted) setState(() => _reenviandoWa = false);
                                      }
                                    },
                              icon: _reenviandoWa
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.send_outlined),
                              label: Text(_reenviandoWa ? 'Enviando…' : 'Reenviar alerta WhatsApp'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.mark_email_unread_outlined, size: 20, color: Theme.of(context).colorScheme.primary),
                                const SizedBox(width: 8),
                                Text(
                                  'Notificação por e-mail',
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _InfoRow(
                              label: 'Status',
                              value: (d.notificacaoEmailStatus != null && d.notificacaoEmailStatus!.isNotEmpty)
                                  ? _labelEmailNotificacao(d.notificacaoEmailStatus)
                                  : '—',
                            ),
                            if (d.notificacaoEmailEnviadoEm != null)
                              _InfoRow(
                                label: 'Enviado em',
                                value: formatDateTimePt(d.notificacaoEmailEnviadoEm),
                              ),
                            if (d.notificacaoEmailErro != null && d.notificacaoEmailErro!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  'Detalhe: ${d.notificacaoEmailErro}',
                                  style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13),
                                ),
                              ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _reenviandoEmail || !podeEditar
                                  ? null
                                  : () async {
                                      setState(() => _reenviandoEmail = true);
                                      try {
                                        await ref.read(denunciaNotificationServiceProvider).reenviarAlertaEmail(
                                              denunciaId: d.id,
                                              force: true,
                                            );
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Solicitação de reenvio por e-mail enviada.')),
                                        );
                                        await _refresh();
                                      } on AppException catch (e) {
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text(e.message)),
                                        );
                                      } finally {
                                        if (mounted) setState(() => _reenviandoEmail = false);
                                      }
                                    },
                              icon: _reenviandoEmail
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.email_outlined),
                              label: Text(_reenviandoEmail ? 'Enviando…' : 'Reenviar alerta por e-mail'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (d.tipo == TipoDenuncia.anonima)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Denunciante', style: Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 8),
                              const Text('Anônima'),
                              if (d.emailContatoOpcional != null && d.emailContatoOpcional!.isNotEmpty)
                                _InfoRow(label: 'E-mail contato', value: d.emailContatoOpcional!),
                            ],
                          ),
                        ),
                      )
                    else
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Denunciante', style: Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 8),
                              _InfoRow(label: 'Nome', value: d.nome ?? '—'),
                              _InfoRow(label: 'Telefone', value: d.telefone ?? '—'),
                              _InfoRow(label: 'E-mail', value: d.email ?? '—'),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Descrição', style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 8),
                            SelectableText(d.mensagem, style: Theme.of(context).textTheme.bodyLarge),
                          ],
                        ),
                      ),
                    ),
                    if (d.imagemUrl != null && d.imagemUrl!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: WebSafeNetworkImage(
                          imageUrl: d.imagemUrl!,
                          width: double.infinity,
                          fit: BoxFit.contain,
                          loadingPlaceholder: const SizedBox(
                            height: 200,
                            child: LoadingView(),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextField(
                      controller: _obsCtrl,
                      onChanged: (_) => _obsUsuarioEditou = true,
                      readOnly: !podeEditar,
                      decoration: const InputDecoration(
                        labelText: 'Observações internas (campo legado)',
                        alignLabelWithHint: true,
                        border: OutlineInputBorder(),
                        helperText: 'Prefira notas internas abaixo para rastreabilidade.',
                      ),
                      maxLines: 4,
                    ),
                    const SizedBox(height: 8),
                    if (podeEditar)
                      FilledButton.tonal(
                        onPressed: () async {
                          await ref.read(denunciaAdminServiceProvider).atualizarObservacaoInterna(
                                denunciaId: d.id,
                                observacaoInterna: _obsCtrl.text.trim().isEmpty ? null : _obsCtrl.text.trim(),
                              );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Observações salvas')));
                          await _refresh();
                        },
                        child: const Text('Salvar observações'),
                      ),
                    const SizedBox(height: 24),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Governança do caso',
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Campos internos para rastreabilidade. O histórico oficial registra alterações.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Comitê e decisão',
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _govResponsavelCtrl,
                              readOnly: !podeEditar,
                              decoration: const InputDecoration(
                                labelText: 'Responsável principal',
                                border: OutlineInputBorder(),
                                helperText: 'Nome ou papel (texto livre).',
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Participantes autorizados',
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                            const SizedBox(height: 6),
                            if (_participantesComite.isNotEmpty)
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: _participantesComite
                                    .map(
                                      (p) => InputChip(
                                        label: Text(
                                          p.nome.trim().isNotEmpty ? '${p.nome} · ${p.uid}' : p.uid,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        onDeleted: !podeEditar
                                            ? null
                                            : () => setState(() {
                                                  _participantesComite =
                                                      _participantesComite.where((x) => x.uid != p.uid).toList();
                                                }),
                                      ),
                                    )
                                    .toList(),
                              ),
                            if (podeEditar) ...[
                              const SizedBox(height: 8),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _partUidCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'UID (Firebase Auth)',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: _partNomeCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'Nome para exibição',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Adicionar participante',
                                    onPressed: () {
                                      final uid = _partUidCtrl.text.trim();
                                      if (uid.isEmpty) return;
                                      if (_participantesComite.length >= 24) return;
                                      if (_participantesComite.any((p) => p.uid == uid)) return;
                                      setState(() {
                                        _participantesComite = [
                                          ..._participantesComite,
                                          ParticipanteComiteRef(uid: uid, nome: _partNomeCtrl.text.trim()),
                                        ];
                                        _partUidCtrl.clear();
                                        _partNomeCtrl.clear();
                                      });
                                    },
                                    icon: const Icon(Icons.person_add_outlined),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 12),
                            TextField(
                              controller: _govParecerCtrl,
                              readOnly: !podeEditar,
                              decoration: const InputDecoration(
                                labelText: 'Parecer final (análise / conclusão)',
                                border: OutlineInputBorder(),
                                helperText: 'Texto descritivo da análise colegiada.',
                              ),
                              maxLines: 4,
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<TipoDecisaoColegiado>(
                              // ignore: deprecated_member_use
                              value: _govTipoDecisao,
                              decoration: const InputDecoration(
                                labelText: 'Decisão objetiva',
                                border: OutlineInputBorder(),
                              ),
                              items: TipoDecisaoColegiado.values
                                  .map(
                                    (t) => DropdownMenuItem(
                                      value: t,
                                      child: Text(t.labelPt),
                                    ),
                                  )
                                  .toList(),
                              onChanged: !podeEditar
                                  ? null
                                  : (v) {
                                      if (v != null) setState(() => _govTipoDecisao = v);
                                    },
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _govDecisaoCtrl,
                              readOnly: !podeEditar,
                              decoration: const InputDecoration(
                                labelText: 'Complemento da decisão (texto livre, opcional)',
                                border: OutlineInputBorder(),
                                helperText: 'Detalhe quando “Outro” ou nota adicional. Denúncias antigas podem ter texto legado só no parecer.',
                              ),
                              maxLines: 3,
                            ),
                            if (d.decisaoEm != null ||
                                (d.decididoPor != null && d.decididoPor!.isNotEmpty)) ...[
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Última formalização',
                                      style: Theme.of(context).textTheme.labelLarge,
                                    ),
                                    if (d.decisaoEm != null)
                                      Text('Data: ${formatDateTimePt(d.decisaoEm)}'),
                                    if (d.decididoPor != null && d.decididoPor!.isNotEmpty)
                                      Text(
                                        'Quem registrou: ${(d.decididoPorNome != null && d.decididoPorNome!.trim().isNotEmpty) ? d.decididoPorNome! : d.decididoPor!}',
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                            const Divider(height: 28),
                            Text(
                              'Classificação e encerramento',
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<ClassificacaoRiscoCompliance>(
                              // ignore: deprecated_member_use
                              value: _govRisco,
                              decoration: const InputDecoration(
                                labelText: 'Classificação de risco',
                                border: OutlineInputBorder(),
                              ),
                              items: ClassificacaoRiscoCompliance.values
                                  .map(
                                    (r) => DropdownMenuItem(
                                      value: r,
                                      child: Text(r.labelPt),
                                    ),
                                  )
                                  .toList(),
                              onChanged: !podeEditar
                                  ? null
                                  : (v) {
                                      if (v != null) setState(() => _govRisco = v);
                                    },
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _govMotivoCtrl,
                              readOnly: !podeEditar,
                              decoration: const InputDecoration(
                                labelText: 'Motivo de arquivamento ou conclusão (interno)',
                                border: OutlineInputBorder(),
                              ),
                              maxLines: 3,
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (podeEditar)
                                  FilledButton(
                                    onPressed: () async {
                                      final uid = ref.read(firebaseAuthProvider).currentUser?.uid ?? '';
                                      await ref.read(denunciaAdminServiceProvider).salvarPainelCompliance(
                                            atual: d,
                                            uid: uid,
                                            responsavelAtribuicao: _govResponsavelCtrl.text,
                                            risco: _govRisco,
                                            parecerFinal: _govParecerCtrl.text,
                                            tipoDecisao: _govTipoDecisao,
                                            participantesComite: _participantesComite,
                                            decisaoFinal: _govDecisaoCtrl.text,
                                            motivoEncerramento: _govMotivoCtrl.text,
                                            formalizadoPorNome: usuario?.nome,
                                          );
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Dados de governança salvos.')),
                                      );
                                      await _refresh();
                                    },
                                    child: const Text('Salvar governança'),
                                  ),
                                if (podeEditar && (usuario?.nome ?? '').trim().isNotEmpty)
                                  OutlinedButton(
                                    onPressed: () {
                                      final n = (usuario?.nome ?? '').trim();
                                      if (n.isEmpty) return;
                                      setState(() => _govResponsavelCtrl.text = n);
                                    },
                                    child: const Text('Assumir como responsável'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Alterar status operacional',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<StatusDenuncia>(
                      // ignore: deprecated_member_use
                      value: d.status,
                      decoration: const InputDecoration(
                        labelText: 'Status',
                        border: OutlineInputBorder(),
                      ),
                      items: StatusDenuncia.values
                          .map((s) => DropdownMenuItem(value: s, child: Text(s.labelPt)))
                          .toList(),
                      onChanged: !podeEditar
                          ? null
                          : (nv) async {
                              if (nv == null || nv == d.status) return;
                              final uid = ref.read(firebaseAuthProvider).currentUser?.uid ?? '';
                              await ref.read(denunciaAdminServiceProvider).alterarStatus(
                                    atual: d,
                                    novo: nv,
                                    uid: uid,
                                    observacaoInterna: _observacaoInternaParaFirestore(),
                                    observacao: 'Status alterado para "${nv.labelPt}".',
                                  );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Status: ${nv.labelPt}')),
                              );
                              await _refresh();
                            },
                    ),
                    if (podeEditar) ...[
                      const SizedBox(height: 20),
                      Text('Prioridade', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<PrioridadeDenuncia>(
                        // ignore: deprecated_member_use
                        value: d.prioridade,
                        decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Prioridade'),
                        items: PrioridadeDenuncia.values
                            .map((p) => DropdownMenuItem(value: p, child: Text(p.labelPt)))
                            .toList(),
                        onChanged: (nv) async {
                          if (nv == null || nv == d.prioridade) return;
                          final uid = ref.read(firebaseAuthProvider).currentUser?.uid ?? '';
                          await ref.read(denunciaAdminServiceProvider).alterarPrioridade(
                                atual: d,
                                novo: nv,
                                uid: uid,
                                observacao: null,
                              );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Prioridade: ${nv.labelPt}')),
                          );
                          await _refresh();
                        },
                      ),
                    ],
                    const SizedBox(height: 24),
                    TextField(
                      controller: _andamentoCtrl,
                      readOnly: !podeEditar,
                      decoration: const InputDecoration(
                        labelText: 'Registrar andamento (histórico)',
                        alignLabelWithHint: true,
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: !podeEditar
                          ? null
                          : () async {
                        final uid = ref.read(firebaseAuthProvider).currentUser?.uid ?? '';
                        if (_andamentoCtrl.text.trim().isEmpty) return;
                        await ref.read(denunciaAdminServiceProvider).registrarAndamento(
                              atual: d,
                              uid: uid,
                              texto: _andamentoCtrl.text.trim(),
                            );
                        _andamentoCtrl.clear();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Andamento registrado')));
                      },
                      child: const Text('Registrar andamento'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: !podeEditar
                          ? null
                          : () async {
                        final uid = ref.read(firebaseAuthProvider).currentUser?.uid ?? '';
                        await ref.read(denunciaAdminServiceProvider).arquivar(
                              atual: d,
                              uid: uid,
                              observacaoInterna: _observacaoInternaParaFirestore(),
                            );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Arquivada')));
                        await _refresh();
                      },
                      icon: const Icon(Icons.archive_outlined),
                      label: const Text('Arquivar'),
                    ),
                    const SizedBox(height: 24),
                    Text('Notas internas', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                    notas.when(
                      data: (items) => Column(
                        children: items
                            .map(
                              (n) => ListTile(
                                dense: true,
                                title: Text(n.texto),
                                subtitle: Text(
                                  '${formatDateTimePt(n.createdAt)} · ${n.autorNome ?? n.autorUid}',
                                ),
                              ),
                            )
                            .toList(),
                      ),
                      loading: () => const Padding(
                        padding: EdgeInsets.all(8),
                        child: LoadingView(),
                      ),
                      error: (e, _) => UserFacingAsyncError(
                        error: e,
                        title: 'Notas internas',
                        onRetry: () => ref.invalidate(_notasInternasProvider(widget.denunciaId)),
                      ),
                    ),
                    if (podeEditar) ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: _novaNotaInternaCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nova nota interna',
                          border: OutlineInputBorder(),
                        ),
                        maxLines: 3,
                      ),
                      const SizedBox(height: 8),
                      FilledButton.tonal(
                        onPressed: () async {
                          final t = _novaNotaInternaCtrl.text.trim();
                          if (t.isEmpty) return;
                          final uid = ref.read(firebaseAuthProvider).currentUser?.uid ?? '';
                          await ref.read(denunciaNotaInternaRepositoryProvider).add(
                                DenunciaNotaInterna(
                                  id: '',
                                  denunciaId: d.id,
                                  empresaId: d.empresaId,
                                  texto: t,
                                  autorUid: uid,
                                  autorNome: usuario?.nome,
                                ),
                              );
                          _novaNotaInternaCtrl.clear();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nota adicionada')));
                          await _refresh();
                        },
                        child: const Text('Adicionar nota interna'),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Text(
                      'Histórico oficial',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    hist.when(
                      data: (items) => Column(
                        children: items
                            .map(
                              (h) => ListTile(
                                title: Text(_tituloHistoricoLinha(h)),
                                subtitle: Text(
                                  '${formatDateTimePt(h.createdAt)} · ator: ${h.alteradoPor}\n${h.observacao ?? ""}',
                                ),
                              ),
                            )
                            .toList(),
                      ),
                      loading: () => const Padding(
                        padding: EdgeInsets.all(16),
                        child: LoadingView(),
                      ),
                      error: (e, _) => UserFacingAsyncError(
                        error: e,
                        title: 'Histórico oficial',
                        onRetry: () => ref.invalidate(_historicoProvider(widget.denunciaId)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('Logs de envio (WhatsApp)', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                    logs.when(
                      data: (items) => Column(
                        children: items
                            .map(
                              (l) => ListTile(
                                dense: true,
                                title: Text(l.status),
                                subtitle: Text(
                                  [
                                    if (l.empresaId != null) 'Empresa: ${l.empresaId}',
                                    l.resposta ?? l.canal,
                                  ].join(' · '),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                      loading: () => const SizedBox.shrink(),
                      error: (_, __) => const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
        loading: () => const LoadingView(message: 'Carregando…'),
        error: (e, _) => UserFacingAsyncError(
          error: e,
          title: 'Denúncia',
          onRetry: () => ref.invalidate(_denunciaOnceProvider(widget.denunciaId)),
        ),
      ),
    );
  }
}

String _tituloHistoricoLinha(DenunciaHistorico h) {
  switch (h.tipoEvento) {
    case HistoricoDenunciaTipo.andamento:
      return 'Andamento oficial';
    case HistoricoDenunciaTipo.mudancaPrioridade:
      return 'Prioridade: ${h.prioridadeAnterior ?? "?"} → ${h.prioridadeNova ?? "?"}';
    case HistoricoDenunciaTipo.mudancaStatus:
      return 'Status: ${h.statusAnterior ?? "?"} → ${h.novoStatus}';
    case HistoricoDenunciaTipo.mudancaGovernanca:
      return 'Governança do caso';
  }
}

List<Widget> _etapasStatusLinhas(Denuncia d) {
  final m = d.etapasStatusEm;
  if (m == null || m.isEmpty) return const [];
  final entries = m.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
  return entries
      .map(
        (e) => _InfoRow(
          label: StatusDenuncia.fromString(e.key)?.labelPt ?? e.key,
          value: formatDateTimePt(e.value),
        ),
      )
      .toList();
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(child: SelectableText(value)),
        ],
      ),
    );
  }
}

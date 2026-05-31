import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utils/launch_external_uri.dart';
import '../../core/saas/saas_access_policy.dart';
import '../../core/utils/date_utils.dart';
import '../../models/empresa.dart';
import '../../models/plano_contrato_admin.dart';
import '../../models/usuario_admin.dart';
import '../../providers/providers.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/user_facing_async_error.dart';

final _cobrancasSaasStreamProvider = StreamProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  if (u == null || u.empresaId.isEmpty) return Stream.value(const []);
  return ref.watch(cobrancaSaasRepositoryProvider).streamPorEmpresa(u.empresaId);
});

/// Hub de assinatura SaaS MasterPalm, planos e histórico de cobranças.
class AdminAssinaturaScreen extends ConsumerStatefulWidget {
  const AdminAssinaturaScreen({super.key});

  @override
  ConsumerState<AdminAssinaturaScreen> createState() => _AdminAssinaturaScreenState();
}

class _AdminAssinaturaScreenState extends ConsumerState<AdminAssinaturaScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  bool _checkoutLoading = false;
  bool _cancelandoRenovacao = false;
  String? _mpQueryHandled;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    Future.microtask(() {
      ref.read(saasBillingServiceProvider).espelharBillingLegado();
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _abrirCheckout(String tipo) async {
    setState(() => _checkoutLoading = true);
    try {
      var base = '';
      if (kIsWeb) {
        final u = Uri.base;
        if (u.hasScheme && (u.scheme == 'http' || u.scheme == 'https')) {
          base = u.origin;
        }
      }
      final url = await ref.read(saasBillingServiceProvider).criarCheckout(
            tipo: tipo,
            appBaseUrl: base.isEmpty ? null : base,
          );
      final uri = Uri.parse(url);
      final ok = await launchExternalUri(uri);
      if (!ok) {
        throw AppException('Não foi possível abrir o checkout.');
      }
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
      }
    } finally {
      if (mounted) setState(() => _checkoutLoading = false);
    }
  }

  Future<void> _cancelarRenovacao() async {
    final empresa = ref.read(empresaAdminStreamProvider).valueOrNull;
    final usuario = ref.read(currentUsuarioAdminProvider).valueOrNull;
    final billing = empresa?.saasBilling;
    final garantiaAte = billing?.garantiaReembolsoAte;
    final st = (billing?.assinaturaStatus ?? usuario?.assinaturaStatus ?? '').toLowerCase();
    final rawPlano = (billing?.planoContrato ?? usuario?.planoContrato ?? '').trim().toLowerCase();
    final proPlano =
        rawPlano == 'mensal' || rawPlano == 'trimestral' || rawPlano == 'anual';
    final emGarantia = billing?.garantiaReembolsoEfetuado != true &&
        garantiaAte != null &&
        DateTime.now().isBefore(garantiaAte) &&
        proPlano &&
        (st == 'ativa' || st == 'em_trial');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(emGarantia ? 'Cancelar na garantia de 7 dias?' : 'Cancelar renovação?'),
        content: Text(
          emGarantia
              ? 'Seu primeiro pagamento Pro está dentro da garantia. Ao confirmar, o valor será reembolsado '
                  'integralmente pelo Mercado Pago (o prazo no cartão/conta depende do banco emissor) e o plano '
                  'voltará ao grátis sem acesso operacional até novo teste ou assinatura.'
              : 'Você continua com acesso ao painel até o fim do período já pago. '
                  'Depois dessa data, será necessário assinar de novo para voltar a usar as funções operacionais.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _cancelandoRenovacao = true);
    try {
      final res = await ref.read(saasBillingServiceProvider).cancelarRenovacaoAssinatura();
      await ref.read(saasBillingServiceProvider).espelharBillingLegado();
      if (!mounted) return;
      final reembolso = res['reembolsoGarantia'] == true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            reembolso
                ? 'Reembolso solicitado. O plano foi atualizado; o valor retorna pelo Mercado Pago conforme regras do meio de pagamento.'
                : 'Renovação cancelada. O acesso permanece até o fim da vigência atual.',
          ),
        ),
      );
    } on AppException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    } finally {
      if (mounted) setState(() => _cancelandoRenovacao = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;
    final empresaAsync = ref.watch(empresaAdminStreamProvider);
    final empresa = empresaAsync.valueOrNull;
    final liberada = SaasAccessPolicy.operacaoLiberada(empresa: empresa, usuario: usuario);

    final qp = GoRouterState.of(context).uri.queryParameters['mp'];
    if (qp != null && qp != _mpQueryHandled) {
      _mpQueryHandled = qp;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final msg = switch (qp) {
          'ok' => 'Pagamento registrado. A assinatura pode levar alguns instantes para atualizar.',
          'pending' => 'Pagamento pendente. Quando for confirmado, sua assinatura será atualizada automaticamente.',
          'fail' => 'Pagamento não concluído. Você pode tentar novamente quando quiser.',
          _ => null,
        };
        if (msg != null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        }
      });
    }

    if (usuario == null || !usuario.ativo) {
      return const Scaffold(body: Center(child: Text('Sessão inválida.')));
    }

    if (!usuario.podeAdministrarTenant) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Assinatura MasterPalm'),
          actions: [
            IconButton(
              onPressed: () async {
                await ref.read(authRepositoryProvider).signOut();
                if (context.mounted) context.go('/admin/login');
              },
              icon: const Icon(Icons.logout),
              tooltip: 'Sair',
            ),
          ],
        ),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Apenas o administrador principal da empresa pode gerenciar planos e cobrança do MasterPalm.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final df = DateFormat('dd/MM/yyyy HH:mm', 'pt_BR');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Assinatura MasterPalm'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Resumo'),
            Tab(text: 'Planos'),
            Tab(text: 'Cobranças'),
          ],
        ),
        leading: liberada
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => context.go('/admin/dashboard'),
              )
            : null,
        actions: [
          IconButton(
            onPressed: () async {
              await ref.read(authRepositoryProvider).signOut();
              if (context.mounted) context.go('/admin/login');
            },
            icon: const Icon(Icons.logout),
            tooltip: 'Sair',
          ),
        ],
      ),
      drawer: AdminDrawer(usuario: usuario),
      body: TabBarView(
        controller: _tabs,
        children: [
          _ResumoTab(
            tabController: _tabs,
            usuario: usuario,
            empresa: empresa,
            liberada: liberada,
            df: df,
            onCancelarRenovacao: _cancelarRenovacao,
            cancelandoRenovacao: _cancelandoRenovacao,
          ),
          _PlanosTab(
            checkoutLoading: _checkoutLoading,
            onContratar: _abrirCheckout,
          ),
          _CobrancasTab(df: df),
        ],
      ),
    );
  }
}

class _ResumoTab extends StatelessWidget {
  const _ResumoTab({
    required this.tabController,
    required this.usuario,
    required this.empresa,
    required this.liberada,
    required this.df,
    required this.onCancelarRenovacao,
    required this.cancelandoRenovacao,
  });

  final TabController tabController;
  final UsuarioAdmin usuario;
  final Empresa? empresa;
  final bool liberada;
  final DateFormat df;
  final Future<void> Function() onCancelarRenovacao;
  final bool cancelandoRenovacao;

  @override
  Widget build(BuildContext context) {
    final billing = empresa?.saasBilling;
    final rawPlano = (billing?.planoContrato ?? usuario.planoContrato ?? '').trim();
    final plano = rawPlano == 'pendente_escolha'
        ? null
        : PlanoContratoAdmin.fromFirestore(rawPlano.isEmpty ? null : rawPlano) ?? PlanoContratoAdmin.free;
    final status = (billing?.assinaturaStatus ?? usuario.assinaturaStatus ?? '—').toString();
    final renovacaoCancelada = billing?.renovacaoCancelada ?? false;
    final garantiaAte = billing?.garantiaReembolsoAte;
    final garantiaOk = billing?.garantiaReembolsoEfetuado == true;
    final trialFim = billing?.trialFim ?? usuario.trialFim;
    final expira = billing?.assinaturaExpiraEm ?? usuario.assinaturaExpiraEm;
    final slots = billing?.filiaisSlotsPagos ?? usuario.filiaisSlotsPagos ?? 0;

    final statusLabel = switch (status.toLowerCase()) {
      'em_trial' => 'Período de teste',
      'ativa' => 'Assinatura ativa',
      'vencida' => 'Assinatura vencida',
      'pendente' => 'Aguardando pagamento',
      'pendente_escolha' => 'Aguardando escolha do plano',
      'gratuito' => 'Plano gratuito (legado)',
      _ => status,
    };

    final stLower = status.toLowerCase();
    final pcLower = rawPlano.toLowerCase();
    final podeCancelarRenovacao =
        liberada && !renovacaoCancelada && (stLower == 'ativa' || stLower == 'em_trial');
    final mostrarGarantia = garantiaAte != null &&
        !garantiaOk &&
        (pcLower == 'mensal' || pcLower == 'trimestral' || pcLower == 'anual') &&
        (stLower == 'ativa' || stLower == 'em_trial') &&
        DateTime.now().isBefore(garantiaAte);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (!liberada)
          Card(
            color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.35),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.pause_circle_outline, color: Theme.of(context).colorScheme.error),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Período de teste encerrado ou assinatura inativa',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'O acesso operacional ao painel foi suspenso. Seus dados permanecem seguros. '
                    'Contrate um plano na aba Planos para reativar denúncias, apoio psicológico e demais funções.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
        if (!liberada) const SizedBox(height: 16),
        Text('Situação atual', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _linhaResumo(context, 'Plano contratado', plano?.labelComercial ?? '—'),
                _linhaResumo(context, 'Status', statusLabel),
                if (trialFim != null && status.toLowerCase() == 'em_trial')
                  _linhaResumo(context, 'Teste até', formatDateTimePt(trialFim)),
                if (expira != null && status.toLowerCase() == 'ativa')
                  _linhaResumo(context, 'Próxima renovação (referência)', df.format(expira)),
                _linhaResumo(
                  context,
                  'Unidades adicionais ativadas',
                  '$slots (taxa única por unidade além da primeira)',
                ),
                if (mostrarGarantia) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Garantia de 7 dias: cancelamento com reembolso integral até ${df.format(garantiaAte)} '
                    '(use o botão abaixo).',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.tertiary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
                if (renovacaoCancelada) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Renovação cancelada: o acesso segue até a data de fim do período atual.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (podeCancelarRenovacao) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: cancelandoRenovacao ? null : () => onCancelarRenovacao(),
            icon: cancelandoRenovacao
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cancel_outlined),
            label: Text(cancelandoRenovacao ? 'Processando…' : 'Cancelar renovação futura'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: () => tabController.animateTo(1),
          icon: const Icon(Icons.view_list_outlined),
          label: const Text('Ver planos e pagamento'),
          style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => tabController.animateTo(2),
          icon: const Icon(Icons.receipt_long_outlined),
          label: const Text('Histórico de cobranças'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
        ),
      ],
    );
  }

  Widget _linhaResumo(BuildContext context, String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 200,
            child: Text(k, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Expanded(child: Text(v, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }
}

class _PlanosTab extends StatelessWidget {
  const _PlanosTab({
    required this.checkoutLoading,
    required this.onContratar,
  });

  final bool checkoutLoading;
  final Future<void> Function(String tipo) onContratar;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Planos Pro MasterPalm CIPA',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          'O plano grátis inclui 7 dias de teste no primeiro acesso. No primeiro pagamento Pro você ganha mais 7 dias '
          'de bônus na vigência (uma vez por conta). Nos primeiros 7 dias após esse pagamento você pode cancelar por '
          'aqui: o valor é reembolsado integralmente pelo Mercado Pago e o plano volta ao grátis. '
          'Unidades adicionais: taxa única de ativação.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        _PlanoCard(
          destaque: false,
          titulo: 'Pro Mensal',
          preco: 'R\$ 99,90',
          subtitulo: 'por mês',
          bullet: 'Flexibilidade mensal para equipes em expansão.',
          badge: null,
          onContratar: checkoutLoading ? null : () => onContratar('mensal'),
        ),
        const SizedBox(height: 12),
        _PlanoCard(
          destaque: false,
          titulo: 'Pro Trimestral',
          preco: 'R\$ 279,90',
          subtitulo: 'por trimestre',
          bullet: 'Economia em relação ao mensal, com previsibilidade trimestral.',
          badge: 'Economia vs. mensal',
          onContratar: checkoutLoading ? null : () => onContratar('trimestral'),
        ),
        const SizedBox(height: 12),
        _PlanoCard(
          destaque: true,
          titulo: 'Pro Anual',
          preco: 'R\$ 999,90',
          subtitulo: 'por ano',
          bullet: 'Melhor custo-benefício para operação contínua.',
          badge: 'Melhor custo-benefício',
          onContratar: checkoutLoading ? null : () => onContratar('anual'),
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Filiais adicionais', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Text(
                  'R\$ 49,90 por unidade — taxa única de ativação, cobrada ao cadastrar uma nova filial quando não houver vaga no plano. '
                  'Use Configuração → Nova filial (pré-cadastro e pagamento no mesmo fluxo).',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: checkoutLoading
                      ? null
                      : () {
                          context.go('/admin/configuracao');
                        },
                  icon: const Icon(Icons.storefront_outlined),
                  label: const Text('Ir para Configuração — Nova filial'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.business_center_outlined, color: cs.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Corporativo / sob consulta', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      Text(
                        'Para grupos com necessidades específicas, fale com o time MasterPalm.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PlanoCard extends StatelessWidget {
  const _PlanoCard({
    required this.destaque,
    required this.titulo,
    required this.preco,
    required this.subtitulo,
    required this.bullet,
    required this.badge,
    required this.onContratar,
  });

  final bool destaque;
  final String titulo;
  final String preco;
  final String subtitulo;
  final String bullet;
  final String? badge;
  final VoidCallback? onContratar;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: destaque ? 3 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: destaque ? cs.primary : cs.outlineVariant,
          width: destaque ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (badge != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Chip(
                  label: Text(badge!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            Text(titulo, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(preco, style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: cs.primary, fontWeight: FontWeight.w800)),
            Text(subtitulo, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 12),
            Text(bullet, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onContratar,
              child: const Text('Contratar com Mercado Pago'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CobrancasTab extends ConsumerStatefulWidget {
  const _CobrancasTab({required this.df});

  final DateFormat df;

  @override
  ConsumerState<_CobrancasTab> createState() => _CobrancasTabState();
}

class _CobrancasTabState extends ConsumerState<_CobrancasTab> {
  bool _reconciliando = false;

  Future<void> _reconciliar(String cobrancaId) async {
    if (_reconciliando) return;
    setState(() => _reconciliando = true);
    try {
      final res = await ref.read(saasBillingServiceProvider).reconciliarPagamento(cobrancaId: cobrancaId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['jaProcessado'] == true
                ? 'Pagamento já estava processado.'
                : 'Reconciliação enviada. Atualize a página em instantes.',
          ),
        ),
      );
      ref.invalidate(_cobrancasSaasStreamProvider);
    } on AppException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _reconciliando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_cobrancasSaasStreamProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => UserFacingAsyncError(
        error: e,
        title: 'Cobranças',
        message: 'Não foi possível carregar o histórico de cobranças.',
        onRetry: () => ref.invalidate(_cobrancasSaasStreamProvider),
      ),
      data: (list) {
        if (list.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Nenhuma cobrança registrada ainda. Ao concluir um checkout, o histórico aparece aqui.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final c = list[i];
            final tipo = c['tipo'] as String? ?? '—';
            final status = c['status'] as String? ?? '—';
            final cobrancaId = c['id'] as String? ?? '';
            final valor = c['valor'];
            final created = c['createdAt'];
            final podeReconciliar = status == 'pendente' || status == 'pendente_mp';
            DateTime? dt;
            if (created is Timestamp) dt = created.toDate();
            return Card(
              child: ListTile(
                title: Text(tipo, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(dt != null ? widget.df.format(dt) : '—'),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('R\$ $valor', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(status, style: Theme.of(context).textTheme.bodySmall),
                    if (podeReconciliar && cobrancaId.isNotEmpty)
                      TextButton(
                        onPressed: _reconciliando ? null : () => _reconciliar(cobrancaId),
                        child: const Text('Reconciliar'),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

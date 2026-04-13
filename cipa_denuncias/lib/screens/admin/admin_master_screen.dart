import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/masterpalm_dono.dart';
import '../../models/app_config_global.dart';
import '../../models/plano_contrato_admin.dart';
import '../../models/usuario_admin.dart';
import '../../core/errors/app_exception.dart';
import '../../providers/providers.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/loading_view.dart';
import '../../widgets/common/user_facing_async_error.dart';

const _rolesOrdenados = ['leitor', 'operador', 'admin', 'dono'];
const _assinaturasOrdenadas = [
  'gratuito',
  'em_trial',
  'ativa',
  'vencida',
  'pendente',
  'pendente_escolha',
  'bloqueada_dono',
];

String _rotuloAssinaturaMaster(String s) {
  switch (s) {
    case 'bloqueada_dono':
      return 'Bloqueio manual (dono)';
    case 'pendente_escolha':
      return 'Pendente de escolha de plano';
    default:
      return s;
  }
}

/// Painel exclusivo do dono MasterPalm: usuários administrativos e configuração global.
class AdminMasterScreen extends ConsumerWidget {
  const AdminMasterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;
    final authEmail = ref.watch(firebaseAuthProvider).currentUser?.email;
    final pode =
        usuario != null && usuario.ativo && MasterpalmDono.matchesEmail(authEmail);

    if (!pode) {
      return Scaffold(
        appBar: AppBar(title: const Text('Acesso restrito')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock_outline, size: 48, color: Theme.of(context).colorScheme.outline),
                const SizedBox(height: 16),
                Text(
                  'Esta área é exclusiva do dono do aplicativo.',
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.go('/admin/dashboard'),
                  child: const Text('Voltar ao painel'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Administração MasterPalm'),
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
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Planos'),
              Tab(text: 'Cadastrar'),
              Tab(text: 'Usuários'),
              Tab(text: 'Configuração'),
            ],
          ),
        ),
        drawer: AdminDrawer(usuario: usuario),
        body: const TabBarView(
          children: [
            _PlanosTab(),
            _CadastroRapidoTab(),
            _UsuariosMasterTab(),
            _ConfigGlobalTab(),
          ],
        ),
      ),
    );
  }
}

/// Referência rápida dos planos (mesmos valores do cadastro público).
class _PlanosTab extends StatelessWidget {
  const _PlanosTab();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Os planos abaixo são os mesmos oferecidos na tela de login (Criar conta). Teste de 7 dias só no plano gratuito; planos pagos exigem pagamento para liberar o acesso.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        for (final p in PlanoContratoAdmin.values)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.labelPt,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(p.descricaoPt, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 6),
                  Text(
                    'Valor no sistema: ${p.firestoreValue}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.outline),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _CadastroRapidoTab extends ConsumerStatefulWidget {
  const _CadastroRapidoTab();

  @override
  ConsumerState<_CadastroRapidoTab> createState() => _CadastroRapidoTabState();
}

class _CadastroRapidoTabState extends ConsumerState<_CadastroRapidoTab> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _senha = TextEditingController();
  final _senha2 = TextEditingController();
  final _nome = TextEditingController();
  final _empresaId = TextEditingController();
  PlanoContratoAdmin _plano = PlanoContratoAdmin.free;
  bool _loading = false;

  @override
  void dispose() {
    _email.dispose();
    _senha.dispose();
    _senha2.dispose();
    _nome.dispose();
    _empresaId.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await ref.read(adminRegistrationServiceProvider).criarUsuarioPeloDono(
            email: _email.text.trim(),
            password: _senha.text,
            nome: _nome.text.trim(),
            planoContrato: _plano.firestoreValue,
            empresaId: _empresaId.text.trim(),
          );
      ref.invalidate(streamTodosUsuariosAdminMasterProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Usuário criado. Ele pode entrar no painel com este e-mail e senha.')),
      );
      _email.clear();
      _senha.clear();
      _senha2.clear();
      _nome.clear();
      _empresaId.clear();
      setState(() => _plano = PlanoContratoAdmin.free);
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Cria o login no Firebase e o cadastro em usuarios_admin. Deixe o ID da empresa em branco para criar uma empresa nova automaticamente.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 16),
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _nome,
                decoration: const InputDecoration(
                  labelText: 'Nome completo',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                textCapitalization: TextCapitalization.words,
                validator: (v) {
                  if (v == null || v.trim().length < 2) return 'Informe o nome';
                  if (v.trim().length > 120) return 'Nome muito longo';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                decoration: const InputDecoration(
                  labelText: 'E-mail do novo usuário',
                  prefixIcon: Icon(Icons.mail_outline),
                ),
                keyboardType: TextInputType.emailAddress,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Informe o e-mail';
                  if (!v.contains('@')) return 'E-mail inválido';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _senha,
                decoration: const InputDecoration(
                  labelText: 'Senha provisória',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
                obscureText: true,
                validator: (v) {
                  if (v == null || v.length < 8) return 'Mínimo 8 caracteres';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _senha2,
                decoration: const InputDecoration(
                  labelText: 'Confirmar senha',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
                obscureText: true,
                validator: (v) {
                  if (v != _senha.text) return 'As senhas não coincidem';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _empresaId,
                decoration: const InputDecoration(
                  labelText: 'ID da empresa existente (opcional)',
                  prefixIcon: Icon(Icons.business_outlined),
                  helperText: 'Vazio = cria empresa automática com novo ID.',
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<PlanoContratoAdmin>(
                value: _plano, // ignore: deprecated_member_use
                decoration: const InputDecoration(
                  labelText: 'Plano',
                  helperText: 'Mesmos planos do cadastro público.',
                ),
                items: [
                  for (final p in PlanoContratoAdmin.values)
                    DropdownMenuItem(value: p, child: Text(p.labelPt)),
                ],
                onChanged: _loading
                    ? null
                    : (v) {
                        if (v != null) setState(() => _plano = v);
                      },
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loading ? null : _enviar,
                child: _loading
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Criar acesso ao painel'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _UsuariosMasterTab extends ConsumerWidget {
  const _UsuariosMasterTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(streamTodosUsuariosAdminMasterProvider);

    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => UserFacingAsyncError(
        error: e,
        title: 'Usuários',
        onRetry: () => ref.invalidate(streamTodosUsuariosAdminMasterProvider),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const Center(child: Text('Nenhum usuário encontrado.'));
        }
        final hintStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Plano e filiais podem ser definidos manualmente (espelhados na empresa). '
                '"Bloqueio manual" encerra o acesso até nova assinatura ou nova liberação aqui.',
                style: hintStyle,
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: constraints.maxWidth),
                      child: SingleChildScrollView(
                        child: DataTable(
                          columnSpacing: 16,
                          columns: const [
                            DataColumn(label: Text('E-mail')),
                            DataColumn(label: Text('Nome')),
                            DataColumn(label: Text('Empresa ID')),
                            DataColumn(label: Text('Plano')),
                            DataColumn(label: Text('Assinatura')),
                            DataColumn(label: Text('Filiais (slots)')),
                            DataColumn(label: Text('Ativo')),
                            DataColumn(label: Text('Papel')),
                            DataColumn(label: Text('')),
                          ],
                          rows: [
                            for (final u in list)
                              DataRow(
                                cells: [
                                  DataCell(Text(u.email)),
                                  DataCell(Text(u.nome.isEmpty ? '—' : u.nome)),
                                  DataCell(Text(u.empresaId.isEmpty ? '—' : u.empresaId)),
                                  DataCell(Text(PlanoContratoAdmin.fromFirestore(u.planoContrato)?.labelPt ?? '—')),
                                  DataCell(Text(
                                    u.assinaturaStatus == null || u.assinaturaStatus!.isEmpty
                                        ? '—'
                                        : _rotuloAssinaturaMaster(u.assinaturaStatus!),
                                  )),
                                  DataCell(Text('${u.filiaisSlotsPagos ?? 0}')),
                                  DataCell(Text(u.ativo ? 'Sim' : 'Não')),
                                  DataCell(Text(u.role)),
                                  DataCell(
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined),
                                      tooltip: 'Editar',
                                      onPressed: () => _abrirEdicaoUsuario(context, ref, u),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

Future<void> _abrirEdicaoUsuario(BuildContext context, WidgetRef ref, UsuarioAdmin u) async {
  final nomeCtrl = TextEditingController(text: u.nome);
  final empresaCtrl = TextEditingController(text: u.empresaId);
  final filiaisCtrl = TextEditingController(text: '${u.filiaisSlotsPagos ?? 0}');
  var filiaisTextSalvo = '${u.filiaisSlotsPagos ?? 0}';
  var plano = PlanoContratoAdmin.fromFirestore(u.planoContrato) ?? PlanoContratoAdmin.free;
  var assinatura = u.assinaturaStatus ?? 'gratuito';
  if (!_assinaturasOrdenadas.contains(assinatura)) assinatura = 'gratuito';
  var role = u.role;
  if (!_rolesOrdenados.contains(role)) role = 'admin';
  var ativo = u.ativo;
  var nomeSalvo = u.nome;
  var empresaSalvo = u.empresaId;
  bool? ok;
  try {
    ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setLocal) {
            return AlertDialog(
              title: Text('Editar: ${u.email}'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Plano e cobrança são espelhados em usuarios_admin e em empresas/{id}.saasBilling '
                      '(o painel do cliente usa o dado da empresa).',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    Text('E-mail (somente leitura)', style: Theme.of(context).textTheme.labelSmall),
                    Text(u.email),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nomeCtrl,
                      decoration: const InputDecoration(labelText: 'Nome'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: empresaCtrl,
                      decoration: const InputDecoration(
                        labelText: 'ID da empresa (Firestore)',
                        helperText: 'Documento em empresas/ — obrigatório para sincronizar plano/filiais.',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: filiaisCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Slots extras de filial pagos',
                        helperText: 'Cota = 1 matriz + esta quantidade (planos Pro).',
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<PlanoContratoAdmin>(
                      value: plano, // ignore: deprecated_member_use
                      decoration: const InputDecoration(labelText: 'Plano de contrato'),
                      items: [
                        for (final p in PlanoContratoAdmin.values)
                          DropdownMenuItem(value: p, child: Text(p.labelPt)),
                      ],
                      onChanged: (v) => setLocal(() => plano = v ?? PlanoContratoAdmin.free),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: assinatura, // ignore: deprecated_member_use
                      decoration: const InputDecoration(labelText: 'Status da assinatura'),
                      items: [
                        for (final s in _assinaturasOrdenadas)
                          DropdownMenuItem(value: s, child: Text(_rotuloAssinaturaMaster(s))),
                      ],
                      onChanged: (v) => setLocal(() => assinatura = v ?? 'gratuito'),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: role, // ignore: deprecated_member_use
                      decoration: const InputDecoration(labelText: 'Papel'),
                      items: [
                        for (final r in _rolesOrdenados)
                          DropdownMenuItem(value: r, child: Text(r)),
                      ],
                      onChanged: (v) => setLocal(() => role = v ?? 'admin'),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      title: const Text('Conta ativa'),
                      value: ativo,
                      onChanged: (v) => setLocal(() => ativo = v),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Salvar')),
              ],
            );
          },
        );
      },
    );
  } finally {
    nomeSalvo = nomeCtrl.text;
    empresaSalvo = empresaCtrl.text;
    filiaisTextSalvo = filiaisCtrl.text;
    nomeCtrl.dispose();
    empresaCtrl.dispose();
    filiaisCtrl.dispose();
  }

  if (ok != true || !context.mounted) return;

  final slotsRaw = int.tryParse(filiaisTextSalvo.trim()) ?? 0;
  final slotsN = slotsRaw < 0 ? 0 : slotsRaw;

  try {
    await ref.read(usuarioAdminMasterRepositoryProvider).aplicarPlanoManualDono(
          usuarioUid: u.id,
          empresaId: empresaSalvo.trim(),
          planoContrato: plano.firestoreValue,
          assinaturaStatus: assinatura,
          filiaisSlotsPagos: slotsN,
          patchUsuarioAdmin: {
            'nome': nomeSalvo.trim(),
            'empresaId': empresaSalvo.trim(),
            'role': role,
            'ativo': ativo,
          },
        );
    ref.invalidate(streamTodosUsuariosAdminMasterProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Usuário e cobrança da empresa atualizados.')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Falha ao salvar: $e')),
      );
    }
  }
}

class _ConfigGlobalTab extends ConsumerStatefulWidget {
  const _ConfigGlobalTab();

  @override
  ConsumerState<_ConfigGlobalTab> createState() => _ConfigGlobalTabState();
}

class _ConfigGlobalTabState extends ConsumerState<_ConfigGlobalTab> {
  final _textoAjuda = TextEditingController();
  final _emailSuporte = TextEditingController();
  final _obs = TextEditingController();
  int? _assinaturaSnapshot;

  @override
  void dispose() {
    _textoAjuda.dispose();
    _emailSuporte.dispose();
    _obs.dispose();
    super.dispose();
  }

  void _aplicarDe(AppConfigGlobal c) {
    final sig = Object.hash(
      c.textoAjudaPlanos,
      c.emailSuporte,
      c.observacoesDono,
      c.updatedAt?.millisecondsSinceEpoch ?? -1,
    );
    if (_assinaturaSnapshot == sig) return;
    _assinaturaSnapshot = sig;
    _textoAjuda.text = c.textoAjudaPlanos;
    _emailSuporte.text = c.emailSuporte;
    _obs.text = c.observacoesDono;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appConfigGlobalStreamProvider);

    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => UserFacingAsyncError(
        error: e,
        title: 'Configuração global',
        onRetry: () => ref.invalidate(appConfigGlobalStreamProvider),
      ),
      data: (cfg) {
        _aplicarDe(cfg);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Textos e contatos usados no produto (documento Firestore config/app).',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _textoAjuda,
              decoration: const InputDecoration(
                labelText: 'Texto de ajuda sobre planos',
                alignLabelWithHint: true,
              ),
              minLines: 3,
              maxLines: 8,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _emailSuporte,
              decoration: const InputDecoration(
                labelText: 'E-mail de suporte MasterPalm',
              ),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _obs,
              decoration: const InputDecoration(
                labelText: 'Observações internas (donos)',
                alignLabelWithHint: true,
              ),
              minLines: 2,
              maxLines: 6,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () async {
                try {
                  await ref.read(usuarioAdminMasterRepositoryProvider).salvarConfigApp(
                        AppConfigGlobal(
                          textoAjudaPlanos: _textoAjuda.text.trim(),
                          emailSuporte: _emailSuporte.text.trim(),
                          observacoesDono: _obs.text.trim(),
                        ).toFirestore(),
                      );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Configuração salva.')),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Erro: $e')),
                    );
                  }
                }
              },
              icon: const Icon(Icons.save_outlined),
              label: const Text('Salvar configuração'),
            ),
          ],
        );
      },
    );
  }
}

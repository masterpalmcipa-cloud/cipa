import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/default_admin_login.dart';
import '../../core/errors/app_exception.dart';
import '../../core/saas/saas_access_policy.dart';
import '../../core/utils/email_cadastro_admin.dart';
import '../../providers/providers.dart';
import '../../widgets/common/app_brand_logo.dart';

String? _sanitizeNextParam(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  String p;
  try {
    p = Uri.decodeFull(raw);
  } catch (_) {
    return null;
  }
  if (!p.startsWith('/admin/') && !p.startsWith('/d/')) return null;
  if (p.contains('://') || p.contains('..')) return null;
  return p;
}

class AdminLoginScreen extends ConsumerStatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  ConsumerState<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends ConsumerState<AdminLoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _nome = TextEditingController();
  final _passConfirm = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _loading = false;
  bool _modoCadastro = false;
  /// Evita flash "sem perfil" enquanto o primeiro snapshot de `usuarios_admin` chega após o Auth.
  bool _iniciouDelaySemPerfil = false;
  bool _podeMostrarErroSemPerfil = false;

  @override
  void initState() {
    super.initState();
    if (kDebugMode) {
      final e = DefaultAdminLogin.email;
      final p = DefaultAdminLogin.password;
      if (e.isNotEmpty) _email.text = e;
      if (p.isNotEmpty) _pass.text = p;
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    _nome.dispose();
    _passConfirm.dispose();
    super.dispose();
  }

  Future<void> _aposPerfilValido() async {
    final cu = FirebaseAuth.instance.currentUser;
    if (cu != null && !cu.emailVerified) {
      if (!mounted) return;
      context.go('/admin/verificar-email');
      return;
    }
    final uid = ref.read(firebaseAuthProvider).currentUser?.uid;
    if (uid == null) return;
    final u = await ref.read(authRepositoryProvider).fetchUsuarioAdmin(uid);
    if (u == null || !u.ativo) return;
    if (!mounted) return;
    final emp = await ref.read(empresaRepositoryProvider).getById(u.empresaId);
    if (!mounted) return;
    if (SaasAccessPolicy.precisaOnboardingEscolhaPlano(empresa: emp, usuario: u)) {
      context.go('/admin/onboarding-plano');
      return;
    }
    final next = _sanitizeNextParam(GoRouterState.of(context).uri.queryParameters['next']);
    context.go(next ?? '/admin/dashboard');
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await ref.read(authRepositoryProvider).signIn(_email.text.trim(), _pass.text);
      if (!mounted) return;
      final u = await ref.read(authRepositoryProvider).fetchUsuarioAdmin(
            ref.read(firebaseAuthProvider).currentUser!.uid,
          );
      if (u == null || !u.ativo) {
        await ref.read(authRepositoryProvider).signOut();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Usuário sem permissão no painel.')),
        );
        return;
      }
      if (!mounted) return;
      await _aposPerfilValido();
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _cadastrar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final auth = ref.read(authRepositoryProvider);
    final reg = ref.read(adminRegistrationServiceProvider);
    try {
      await auth.signUp(_email.text.trim(), _pass.text);
      try {
        await reg.registrarPerfil(nome: _nome.text.trim());
      } catch (e) {
        await auth.deleteCurrentUserAndSignOut();
        rethrow;
      }
      if (!mounted) return;
      final uid = ref.read(firebaseAuthProvider).currentUser!.uid;
      final u = await auth.fetchUsuarioAdminComRetry(uid);
      if (u == null || !u.ativo) {
        await auth.signOut();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cadastro concluído mas perfil inválido. Entre em contato com o suporte.')),
        );
        return;
      }
      if (!mounted) return;
      await _aposPerfilValido();
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Auth existe mas `usuarios_admin` não (callable falhou, rede, etc.).
  Future<void> _tentarCompletarCadastroPerfil() async {
    final u = ref.read(firebaseAuthProvider).currentUser;
    if (u == null) return;
    final nomeCtrl = TextEditingController(
      text: (u.displayName != null && u.displayName!.trim().length >= 2) ? u.displayName!.trim() : '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Completar cadastro no painel'),
        content: TextField(
          controller: nomeCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Nome completo',
            hintText: 'Mesmo nome usado ao criar a conta',
          ),
          textCapitalization: TextCapitalization.words,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Criar empresa e perfil')),
        ],
      ),
    );
    final nome = nomeCtrl.text.trim();
    nomeCtrl.dispose();
    if (ok != true || !mounted || nome.length < 2) return;

    setState(() => _loading = true);
    try {
      await ref.read(adminRegistrationServiceProvider).registrarPerfil(nome: nome);
      ref.invalidate(currentUsuarioAdminProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cadastro concluído. Carregando o painel…')),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      final jaExiste = e.code == 'already-exists' || e.message.contains('já possui cadastro');
      if (jaExiste) {
        ref.invalidate(currentUsuarioAdminProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Perfil encontrado. Atualizando…')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _validarSenhaCadastro(String? v) {
    if (v == null || v.isEmpty) return 'Informe a senha';
    if (v.length < 8) return 'Use pelo menos 8 caracteres';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authStateProvider);
    final admin = ref.watch(currentUsuarioAdminProvider);

    final esperaPerfil =
        auth.valueOrNull != null && !auth.isLoading && !admin.isLoading && admin.valueOrNull == null;

    if (esperaPerfil) {
      if (!_iniciouDelaySemPerfil) {
        _iniciouDelaySemPerfil = true;
        Future<void>.delayed(const Duration(milliseconds: 900), () {
          if (!mounted) return;
          final a = ref.read(authStateProvider).valueOrNull;
          final u = ref.read(currentUsuarioAdminProvider).valueOrNull;
          if (a != null && u == null) {
            setState(() => _podeMostrarErroSemPerfil = true);
          }
        });
      }
      if (!_podeMostrarErroSemPerfil) {
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      }
    } else {
      _iniciouDelaySemPerfil = false;
      _podeMostrarErroSemPerfil = false;
    }

    if (esperaPerfil) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AppBrandLogo(height: 72, borderRadius: BorderRadius.circular(12)),
                    const SizedBox(height: 12),
                    Icon(Icons.no_accounts_outlined, size: 40, color: Theme.of(context).colorScheme.error),
                    const SizedBox(height: 16),
                    Text(
                      'Conta sem acesso ao painel',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Este e-mail entrou no Firebase, mas o perfil do painel (empresa + usuarios_admin) não foi criado — '
                      'às vezes por instabilidade de rede ou timeout. Toque abaixo para tentar de novo com seu nome.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _loading ? null : _tentarCompletarCadastroPerfil,
                      child: const Text('Completar cadastro agora'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _loading
                          ? null
                          : () async {
                              await ref.read(authRepositoryProvider).signOut();
                            },
                      child: const Text('Sair desta conta'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppBrandLogo.auth(),
                  const SizedBox(height: 16),
                  Text(
                    'Painel CIPA',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _modoCadastro
                        ? 'Após criar a conta, você escolhe o plano no primeiro acesso (grátis 7 dias ou Pro no Mercado Pago). Use um e-mail válido (mínimo 3 letras antes do @).'
                        : 'Acesso restrito a usuários autorizados.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('Entrar'),
                          selected: !_modoCadastro,
                          onSelected: _loading
                              ? null
                              : (v) {
                                  if (v) setState(() => _modoCadastro = false);
                                },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ChoiceChip(
                          label: const Text('Criar conta'),
                          selected: _modoCadastro,
                          onSelected: _loading
                              ? null
                              : (v) {
                                  if (v) setState(() => _modoCadastro = true);
                                },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  if (_modoCadastro) ...[
                    TextFormField(
                      controller: _nome,
                      decoration: const InputDecoration(
                        labelText: 'Nome completo',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      textCapitalization: TextCapitalization.words,
                      validator: (v) {
                        if (v == null || v.trim().length < 2) return 'Informe seu nome';
                        if (v.trim().length > 120) return 'Nome muito longo';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _email,
                    decoration: const InputDecoration(labelText: 'E-mail', prefixIcon: Icon(Icons.mail_outline)),
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    validator: (v) => EmailCadastroAdmin.validarOuErro(v),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _pass,
                    decoration: const InputDecoration(labelText: 'Senha', prefixIcon: Icon(Icons.lock_outline)),
                    obscureText: true,
                    autofillHints: _modoCadastro ? const [AutofillHints.newPassword] : const [AutofillHints.password],
                    validator: _modoCadastro ? _validarSenhaCadastro : (v) {
                      if (v == null || v.isEmpty) return 'Informe a senha';
                      return null;
                    },
                    onFieldSubmitted: (_) => _loading ? null : (_modoCadastro ? _cadastrar() : _login()),
                  ),
                  if (_modoCadastro) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _passConfirm,
                      decoration: const InputDecoration(
                        labelText: 'Confirmar senha',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                      obscureText: true,
                      autofillHints: const [AutofillHints.newPassword],
                      validator: (v) {
                        if (v != _pass.text) return 'As senhas não coincidem';
                        return _validarSenhaCadastro(v);
                      },
                    ),
                  ],
                  const SizedBox(height: 24),
                  if (kDebugMode) ...[
                    Text(
                      DefaultAdminLogin.email.isNotEmpty
                          ? 'Debug: e-mail/senha vindos de --dart-define=CIPA_DEBUG_ADMIN_* (não commite segredos).'
                          : 'Debug: opcionalmente use --dart-define=CIPA_DEBUG_ADMIN_EMAIL e CIPA_DEBUG_ADMIN_PASSWORD.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  FilledButton(
                    onPressed: _loading
                        ? null
                        : () {
                            if (_modoCadastro) {
                              _cadastrar();
                            } else {
                              _login();
                            }
                          },
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    child: _loading
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(_modoCadastro ? 'Criar conta e entrar' : 'Entrar'),
                  ),
                  if (!_modoCadastro) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Primeiro acesso? Crie a conta e depois escolha o plano.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () => context.go('/privacidade'),
                    child: const Text('Privacidade e LGPD'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

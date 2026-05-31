import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/compliance/compliance_aggregated_period.dart';
import '../core/compliance/compliance_dashboard_metrics.dart';
import '../core/compliance/compliance_sp_day.dart';
import '../core/constants/masterpalm_dono.dart';
import '../models/compliance_metricas_diaria.dart';
import '../models/app_config_global.dart';
import '../models/marketing_site_config.dart';
import '../models/denuncia.dart';
import '../models/empresa.dart';
import '../models/politica_compliance.dart';
import '../models/usuario_admin.dart';
import '../repositories/auth_repository.dart';
import '../repositories/usuario_admin_master_repository.dart';
import '../repositories/denuncia_historico_repository.dart';
import '../repositories/compliance_metricas_diarias_repository.dart';
import '../repositories/denuncia_repository.dart';
import '../repositories/empresa_repository.dart';
import '../repositories/log_envio_repository.dart';
import '../repositories/psico_sessao_repository.dart';
import '../repositories/politica_compliance_repository.dart';
import '../repositories/unidade_empresa_repository.dart';
import '../repositories/empresa_integracoes_repository.dart';
import '../repositories/denuncia_nota_interna_repository.dart';
import '../repositories/cobranca_saas_repository.dart';
import '../services/denuncia_admin_service.dart';
import '../services/saas_billing_service.dart';
import '../services/denuncia_anexo_upload_service.dart';
import '../services/denuncia_notification_service.dart';
import '../services/whatsapp_cloud_api_service.dart';
import '../services/acompanhamento_denuncia_service.dart';
import '../services/admin_registration_service.dart';
import '../services/denuncia_submit_service.dart';
import '../services/psico_ia_service.dart';
import '../services/psico_chat_visitante_service.dart';
import '../services/psico_retorno_service.dart';
import '../services/storage_service.dart';

final firebaseAuthProvider = Provider<FirebaseAuth>((ref) => FirebaseAuth.instance);

final firestoreProvider = Provider<FirebaseFirestore>((ref) => FirebaseFirestore.instance);

final firebaseStorageProvider = Provider<FirebaseStorage>((ref) => FirebaseStorage.instance);

/// Mesma região das Cloud Functions (`firebase/functions/src/index.ts`).
final firebaseFunctionsProvider = Provider<FirebaseFunctions>(
  (ref) => FirebaseFunctions.instanceFor(region: 'southamerica-east1'),
);

final denunciaNotificationServiceProvider = Provider<DenunciaNotificationService>(
  (ref) => DenunciaNotificationService(ref.watch(firebaseFunctionsProvider)),
);

final whatsappCloudApiServiceProvider = Provider<WhatsappCloudApiService>(
  (ref) => WhatsappCloudApiService(ref.watch(firebaseFunctionsProvider)),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(firebaseAuthProvider), ref.watch(firestoreProvider)),
);

final adminRegistrationServiceProvider = Provider<AdminRegistrationService>(
  (ref) => AdminRegistrationService(ref.watch(firebaseFunctionsProvider)),
);

final empresaRepositoryProvider = Provider<EmpresaRepository>(
  (ref) => EmpresaRepository(ref.watch(firestoreProvider)),
);

final denunciaRepositoryProvider = Provider<DenunciaRepository>(
  (ref) => DenunciaRepository(ref.watch(firestoreProvider)),
);

/// Amostra compartilhada com o painel P1a: [DenunciaRepository.fetchForDashboard] (limite no repositório).
final denunciasDashboardSampleProvider = FutureProvider.autoDispose<List<Denuncia>>((ref) async {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  if (u == null || !u.ativo) return [];
  return ref.read(denunciaRepositoryProvider).fetchForDashboard(u.empresaId);
});

final complianceMetricasDiariasRepositoryProvider = Provider<ComplianceMetricasDiariasRepository>(
  (ref) => ComplianceMetricasDiariasRepository(ref.watch(firestoreProvider)),
);

/// Agregação diária (dias civis America/SaoPaulo) para o período selecionado + janela anterior (tendência).
final complianceAggregatedWindowsProvider =
    FutureProvider.autoDispose.family<ComplianceAggregatedWindows, DashboardPeriodFilter>((ref, period) async {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  if (u == null || !u.ativo || u.empresaId.isEmpty) {
    return const ComplianceAggregatedWindows();
  }
  if (period == DashboardPeriodFilter.todos) {
    return const ComplianceAggregatedWindows();
  }
  final now = DateTime.now();
  final w = ComplianceDashboardMetrics.windowForFilter(period, now);
  final wPrev = ComplianceDashboardMetrics.previousWindow(period, now);
  if (w == null) {
    return const ComplianceAggregatedWindows();
  }

  final keysCur = ComplianceSpDay.inclusiveDayKeysBetween(w.start, w.end);
  final keysPrev =
      wPrev == null ? <String>[] : ComplianceSpDay.inclusiveDayKeysBetween(wPrev.start, wPrev.end);
  final uniq = {...keysCur, ...keysPrev}.toList()..sort();

  final repo = ref.read(complianceMetricasDiariasRepositoryProvider);
  final docs = await repo.fetchByDayKeys(u.empresaId, uniq);
  final byKey = <String, ComplianceMetricasDiaria?>{};
  for (var i = 0; i < uniq.length; i++) {
    byKey[uniq[i]] = i < docs.length ? docs[i] : null;
  }

  ComplianceAggregatedPeriod? merge(List<String> kk) {
    final parts = kk.map((k) => byKey[k]).toList();
    return ComplianceAggregatedPeriod.merge(parts, kk);
  }

  return ComplianceAggregatedWindows(
    current: merge(keysCur),
    previous: keysPrev.isEmpty ? null : merge(keysPrev),
  );
});

final psicoSessaoRepositoryProvider = Provider<PsicoSessaoRepository>(
  (ref) => PsicoSessaoRepository(ref.watch(firestoreProvider)),
);

final denunciaHistoricoRepositoryProvider = Provider<DenunciaHistoricoRepository>(
  (ref) => DenunciaHistoricoRepository(ref.watch(firestoreProvider)),
);

final logEnvioRepositoryProvider = Provider<LogEnvioRepository>(
  (ref) => LogEnvioRepository(ref.watch(firestoreProvider)),
);

final unidadeEmpresaRepositoryProvider = Provider<UnidadeEmpresaRepository>(
  (ref) => UnidadeEmpresaRepository(ref.watch(firestoreProvider)),
);

final politicaComplianceRepositoryProvider = Provider<PoliticaComplianceRepository>(
  (ref) => PoliticaComplianceRepository(ref.watch(firestoreProvider)),
);

/// Políticas ativas e publicadas para o canal público `/d/:slug/politicas`.
final politicasPublicasPorSlugProvider = FutureProvider.autoDispose.family<List<PoliticaCompliance>, String>((ref, slugRaw) async {
  final slug = slugRaw.trim();
  if (slug.isEmpty) return [];
  final emp = await ref.read(empresaRepositoryProvider).getBySlug(slug);
  if (emp == null || !emp.ativo) return [];
  return ref.read(politicaComplianceRepositoryProvider).fetchPublicadasOrdenadas(emp.id);
});

/// Detalhe público (só ativo+publicado; caso contrário `null`).
final politicaPublicaDetalheProvider =
    FutureProvider.autoDispose.family<PoliticaCompliance?, ({String slug, String politicaId})>((ref, k) async {
  final slug = k.slug.trim();
  final pid = k.politicaId.trim();
  if (slug.isEmpty || pid.isEmpty) return null;
  final emp = await ref.read(empresaRepositoryProvider).getBySlug(slug);
  if (emp == null || !emp.ativo) return null;
  return ref.read(politicaComplianceRepositoryProvider).getByIdLeituraPublica(emp.id, pid);
});

final empresaIntegracoesRepositoryProvider = Provider<EmpresaIntegracoesRepository>(
  (ref) => EmpresaIntegracoesRepository(ref.watch(firestoreProvider)),
);

final cobrancaSaasRepositoryProvider = Provider<CobrancaSaasRepository>(
  (ref) => CobrancaSaasRepository(ref.watch(firestoreProvider)),
);

final saasBillingServiceProvider = Provider<SaasBillingService>(
  (ref) => SaasBillingService(ref.watch(firebaseFunctionsProvider)),
);

/// Empresa do admin logado (stream) — inclui `saasBilling`.
final empresaAdminStreamProvider = StreamProvider<Empresa?>((ref) {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  if (u == null || !u.ativo || u.empresaId.isEmpty) {
    return Stream.value(null);
  }
  return ref.watch(empresaRepositoryProvider).streamForAdmin(u.empresaId).map((list) {
    if (list.isEmpty) return null;
    return list.first;
  });
});

final denunciaNotaInternaRepositoryProvider = Provider<DenunciaNotaInternaRepository>(
  (ref) => DenunciaNotaInternaRepository(ref.watch(firestoreProvider)),
);

final storageServiceProvider = Provider<StorageService>(
  (ref) => StorageService(ref.watch(firebaseStorageProvider)),
);

final denunciaAnexoUploadServiceProvider = Provider<DenunciaAnexoUploadService>(
  (ref) => DenunciaAnexoUploadService(ref.watch(firebaseFunctionsProvider)),
);

final denunciaSubmitServiceProvider = Provider<DenunciaSubmitService>(
  (ref) => DenunciaSubmitService(
    ref.watch(denunciaRepositoryProvider),
    ref.watch(denunciaAnexoUploadServiceProvider),
    ref.watch(firebaseFunctionsProvider),
  ),
);

final psicoRetornoServiceProvider = Provider<PsicoRetornoService>(
  (ref) => PsicoRetornoService(ref.watch(firebaseFunctionsProvider)),
);

final psicoIaServiceProvider = Provider<PsicoIaService>(
  (ref) => PsicoIaService(ref.watch(firebaseFunctionsProvider)),
);

final psicoChatVisitanteServiceProvider = Provider<PsicoChatVisitanteService>(
  (ref) => PsicoChatVisitanteService(ref.watch(firebaseFunctionsProvider)),
);

/// Empresa ativa do canal público (por slug da URL). Usado em apoio psicológico e denúncia.
final empresaPorSlugPublicoProvider = FutureProvider.autoDispose.family<Empresa?, String>((ref, slug) async {
  final s = slug.trim();
  if (s.isEmpty) return null;
  return ref.watch(empresaRepositoryProvider).getBySlug(s);
});

final acompanhamentoDenunciaServiceProvider = Provider<AcompanhamentoDenunciaService>(
  (ref) => AcompanhamentoDenunciaService(ref.watch(firebaseFunctionsProvider)),
);

final denunciaAdminServiceProvider = Provider<DenunciaAdminService>(
  (ref) => DenunciaAdminService(
    ref.watch(denunciaRepositoryProvider),
    ref.watch(denunciaHistoricoRepositoryProvider),
  ),
);

final authStateProvider = StreamProvider<User?>(
  (ref) => ref.watch(authRepositoryProvider).authStateChanges(),
);

/// Atualizações do perfil Firebase (ex.: após [User.reload] — verificação de e-mail).
final firebaseAuthUserStreamProvider = StreamProvider<User?>((ref) {
  return ref.watch(firebaseAuthProvider).userChanges();
});

/// Renovação de sessão/token (ex.: [getIdToken(true)] após verificar e-mail) — refaz redirect do GoRouter.
final firebaseAuthIdTokenStreamProvider = StreamProvider<User?>((ref) {
  return ref.watch(firebaseAuthProvider).idTokenChanges();
});

final currentUsuarioAdminProvider = StreamProvider<UsuarioAdmin?>((ref) async* {
  final auth = ref.watch(authStateProvider);
  final user = auth.valueOrNull;
  if (user == null) {
    yield null;
    return;
  }
  yield* ref.watch(authRepositoryProvider).usuarioAdminStream(user.uid);
});

final usuarioAdminMasterRepositoryProvider = Provider<UsuarioAdminMasterRepository>(
  (ref) => UsuarioAdminMasterRepository(ref.watch(firestoreProvider)),
);

/// Somente o dono do produto (e-mail MasterPalm em Authentication).
final streamTodosUsuariosAdminMasterProvider = StreamProvider<List<UsuarioAdmin>>((ref) {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  final ae = ref.watch(firebaseAuthProvider).currentUser?.email;
  final dono = u != null && u.ativo && MasterpalmDono.matchesEmail(ae);
  if (!dono) return Stream.value(const <UsuarioAdmin>[]);
  return ref.watch(usuarioAdminMasterRepositoryProvider).streamTodosUsuariosAdmin();
});

/// Documento `config/app` (vazio até o primeiro salvamento).
final appConfigGlobalStreamProvider = StreamProvider<AppConfigGlobal>((ref) {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  final ae = ref.watch(firebaseAuthProvider).currentUser?.email;
  final dono = u != null && u.ativo && MasterpalmDono.matchesEmail(ae);
  if (!dono) return Stream.value(const AppConfigGlobal());
  return ref.watch(usuarioAdminMasterRepositoryProvider).streamConfigApp().map((s) {
    if (!s.exists) return const AppConfigGlobal();
    return AppConfigGlobal.fromFirestore(s);
  });
});

/// Textos e links da landing pública (`config/marketing_site`) — leitura sem login; valores efetivos (com padrões).
final marketingSiteConfigStreamProvider = StreamProvider<MarketingSiteConfig>((ref) {
  return ref.watch(usuarioAdminMasterRepositoryProvider).streamMarketingSite().map((s) {
    if (!s.exists) return const MarketingSiteConfig().effective;
    return MarketingSiteConfig.fromFirestore(s).effective;
  });
});

/// Documento bruto (campos vazios = padrão no site) — para tela de edição do dono.
final marketingSiteConfigRawStreamProvider = StreamProvider<MarketingSiteConfig>((ref) {
  return ref.watch(usuarioAdminMasterRepositoryProvider).streamMarketingSite().map((s) {
    if (!s.exists) return const MarketingSiteConfig();
    return MarketingSiteConfig.fromFirestore(s);
  });
});

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);

/// Atualiza o GoRouter quando Auth ou perfil admin mudam (proteção de rotas).
final routerRefreshListenableProvider = Provider<Listenable>((ref) {
  final notifier = ValueNotifier<int>(0);
  void bump() => notifier.value++;
  ref.listen(authStateProvider, (_, __) => bump());
  ref.listen(currentUsuarioAdminProvider, (_, __) => bump());
  ref.listen(firebaseAuthUserStreamProvider, (_, __) => bump());
  ref.listen(firebaseAuthIdTokenStreamProvider, (_, __) => bump());
  ref.onDispose(notifier.dispose);
  return notifier;
});

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/file_download.dart';
import '../../core/utils/firestore_error_ui.dart';
import '../../core/utils/sla_denuncia_helper.dart';
import '../../models/denuncia.dart';
import '../../models/enums.dart';
import '../../models/unidade_empresa.dart';
import '../../providers/providers.dart';
import '../../services/denuncia_export_service.dart';
import '../../widgets/common/admin_drawer.dart';
import '../../widgets/common/email_verification_required_panel.dart';
import '../../widgets/common/error_display.dart';
import '../../widgets/common/loading_view.dart';
import '../../widgets/common/priority_badge.dart';
import '../../widgets/common/sla_bucket_chip.dart';
import '../../widgets/common/status_chip.dart';

final _adminDenunciasStreamProvider = StreamProvider.autoDispose<List<Denuncia>>((ref) {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  if (u == null || !u.ativo) return Stream.value([]);
  return ref.read(denunciaRepositoryProvider).streamDenuncias(u.empresaId, limit: 300);
});

final _unidadesAdminProvider = StreamProvider.autoDispose<List<UnidadeEmpresa>>((ref) {
  final u = ref.watch(currentUsuarioAdminProvider).valueOrNull;
  if (u == null || u.empresaId.isEmpty) return Stream.value(const <UnidadeEmpresa>[]);
  return ref.watch(unidadeEmpresaRepositoryProvider).streamAtivasOrdenadas(u.empresaId);
});

class AdminDenunciasListScreen extends ConsumerStatefulWidget {
  const AdminDenunciasListScreen({super.key});

  @override
  ConsumerState<AdminDenunciasListScreen> createState() => _AdminDenunciasListScreenState();
}

class _AdminDenunciasListScreenState extends ConsumerState<AdminDenunciasListScreen> {
  String _busca = '';
  StatusDenuncia? _status;
  CategoriaDenuncia? _categoria;
  TipoDenuncia? _tipo;
  String? _unidadeIdFiltro;

  Iterable<Denuncia> _filtrar(List<Denuncia> list) {
    return list.where((d) {
      if (_status != null && d.status != _status) return false;
      if (_categoria != null && d.categoria != _categoria) return false;
      if (_tipo != null && d.tipo != _tipo) return false;
      if (_unidadeIdFiltro != null && _unidadeIdFiltro!.isNotEmpty) {
        if (d.unidadeId != _unidadeIdFiltro) return false;
      }
      if (_busca.trim().isNotEmpty) {
        final q = _busca.toLowerCase();
        if (!d.protocolo.toLowerCase().contains(q) &&
            !d.mensagem.toLowerCase().contains(q) &&
            !d.empresaSlug.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_adminDenunciasStreamProvider);
    final usuario = ref.watch(currentUsuarioAdminProvider).valueOrNull;
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 900;

    final unidadesAsync = ref.watch(_unidadesAdminProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Denúncias'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/dashboard'),
        ),
        actions: [
          IconButton(
            tooltip: 'Exportar CSV (filtros atuais)',
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: () async {
              final list = ref.read(_adminDenunciasStreamProvider).valueOrNull ?? [];
              final filtrados = _filtrar(list).toList();
              final csv = DenunciaExportService.csvLista(filtrados);
              await downloadTextFile('denuncias_export.csv', csv);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Arquivo CSV gerado (ou compartilhado no mobile).')),
              );
            },
          ),
        ],
      ),
      drawer: AdminDrawer(usuario: usuario),
      body: async.when(
        data: (list) {
          final filtrados = _filtrar(list).toList()
            ..sort((a, b) {
              final da = a.createdAt ?? DateTime(1970);
              final db = b.createdAt ?? DateTime(1970);
              return db.compareTo(da);
            });

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(
                      width: isWide ? 240 : double.infinity,
                      child: TextField(
                        decoration: const InputDecoration(
                          labelText: 'Busca (protocolo, texto, empresa)',
                          prefixIcon: Icon(Icons.search),
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => setState(() => _busca = v),
                      ),
                    ),
                    DropdownButton<StatusDenuncia?>(
                      value: _status,
                      hint: const Text('Status'),
                      items: [
                        const DropdownMenuItem<StatusDenuncia?>(value: null, child: Text('Todos')),
                        ...StatusDenuncia.values.map(
                          (e) => DropdownMenuItem(value: e, child: Text(e.labelPt)),
                        ),
                      ],
                      onChanged: (v) => setState(() => _status = v),
                    ),
                    DropdownButton<CategoriaDenuncia?>(
                      value: _categoria,
                      hint: const Text('Categoria'),
                      items: [
                        const DropdownMenuItem<CategoriaDenuncia?>(value: null, child: Text('Todas')),
                        ...CategoriaDenuncia.values.map(
                          (e) => DropdownMenuItem(value: e, child: Text(e.labelPt)),
                        ),
                      ],
                      onChanged: (v) => setState(() => _categoria = v),
                    ),
                    DropdownButton<TipoDenuncia?>(
                      value: _tipo,
                      hint: const Text('Tipo'),
                      items: const [
                        DropdownMenuItem<TipoDenuncia?>(value: null, child: Text('Todos')),
                        DropdownMenuItem(value: TipoDenuncia.anonima, child: Text('Anônima')),
                        DropdownMenuItem(value: TipoDenuncia.identificada, child: Text('Identificada')),
                      ],
                      onChanged: (v) => setState(() => _tipo = v),
                    ),
                    unidadesAsync.when(
                      data: (unidades) {
                        if (unidades.isEmpty) return const SizedBox.shrink();
                        return DropdownButton<String?>(
                          value: _unidadeIdFiltro,
                          hint: const Text('Filial'),
                          items: [
                            const DropdownMenuItem<String?>(value: null, child: Text('Todas')),
                            ...unidades.map(
                              (u) => DropdownMenuItem(value: u.id, child: Text(u.nome)),
                            ),
                          ],
                          onChanged: (v) => setState(() => _unidadeIdFiltro = v),
                        );
                      },
                      loading: () => const SizedBox.shrink(),
                      error: (_, __) => const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtrados.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.inbox_outlined,
                                size: 56,
                                color: Theme.of(context).colorScheme.outline,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                list.isEmpty
                                    ? 'Nenhuma denúncia registrada ainda.'
                                    : 'Nenhum resultado para os filtros atuais.',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : isWide
                        ? _TableDesktop(items: filtrados)
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            itemCount: filtrados.length,
                            itemBuilder: (context, i) {
                              final d = filtrados[i];
                              return Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  title: Text(d.protocolo, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  subtitle: Text(
                                    '${d.categoria.labelPt} · ${d.empresaSlug} · ${d.tipo == TipoDenuncia.anonima ? "Anônima" : "Identificada"}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      SlaBucketChip(bucket: slaBucketParaDenuncia(d)),
                                      const SizedBox(height: 4),
                                      StatusChip(status: d.status),
                                      const SizedBox(height: 4),
                                      PriorityBadge(prioridade: d.prioridade),
                                    ],
                                  ),
                                  onTap: () => context.push('/admin/denuncias/${d.id}'),
                                ),
                              );
                            },
                          ),
              ),
            ],
          );
        },
        loading: () => const LoadingView(message: 'Carregando denúncias…'),
        error: (e, _) {
          final u = FirebaseAuth.instance.currentUser;
          if (FirestoreErrorUi.isPermissionDenied(e) && u != null && !u.emailVerified) {
            return EmailVerificationRequiredPanel(
              onRefreshed: () => ref.invalidate(_adminDenunciasStreamProvider),
            );
          }
          return ErrorDisplay(
            message: 'Não foi possível carregar a lista.\n$e',
            onRetry: () => ref.invalidate(_adminDenunciasStreamProvider),
          );
        },
      ),
    );
  }
}

class _TableDesktop extends StatelessWidget {
  const _TableDesktop({required this.items});

  final List<Denuncia> items;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        child: DataTable(
          columns: const [
            DataColumn(label: Text('Protocolo')),
            DataColumn(label: Text('SLA')),
            DataColumn(label: Text('Empresa')),
            DataColumn(label: Text('Tipo')),
            DataColumn(label: Text('Categoria')),
            DataColumn(label: Text('Status')),
            DataColumn(label: Text('Prioridade')),
            DataColumn(label: Text('Data')),
          ],
          rows: items.map((d) {
            return DataRow(
              onSelectChanged: (_) => context.push('/admin/denuncias/${d.id}'),
              cells: [
                DataCell(Text(d.protocolo)),
                DataCell(SlaBucketChip(bucket: slaBucketParaDenuncia(d))),
                DataCell(Text(d.empresaSlug)),
                DataCell(Text(d.tipo == TipoDenuncia.anonima ? 'Anônima' : 'Identificada')),
                DataCell(Text(d.categoria.labelPt)),
                DataCell(Text(d.status.labelPt)),
                DataCell(PriorityBadge(prioridade: d.prioridade)),
                DataCell(Text(d.createdAt != null ? _dataPt(d.createdAt!) : '—')),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  static String _dataPt(DateTime d) {
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }
}

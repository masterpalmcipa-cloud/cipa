import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/errors/app_exception.dart';
import '../../models/acompanhamento_publico_consulta.dart';
import '../../models/enums.dart';
import '../../providers/providers.dart';

/// Consulta anônima por protocolo + PIN (sem listagem; validação no servidor).
class PublicAcompanhamentoScreen extends ConsumerStatefulWidget {
  const PublicAcompanhamentoScreen({super.key, this.protocoloInicial = ''});

  final String protocoloInicial;

  @override
  ConsumerState<PublicAcompanhamentoScreen> createState() => _PublicAcompanhamentoScreenState();
}

class _PublicAcompanhamentoScreenState extends ConsumerState<PublicAcompanhamentoScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _protocoloCtrl;
  late final TextEditingController _pinCtrl;
  bool _loading = false;
  AcompanhamentoPublicoConsulta? _resultado;

  @override
  void initState() {
    super.initState();
    _protocoloCtrl = TextEditingController(text: widget.protocoloInicial.trim());
    _pinCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _protocoloCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _consultar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _resultado = null;
    });
    try {
      final svc = ref.read(acompanhamentoDenunciaServiceProvider);
      final r = await svc.consultar(
        protocolo: _protocoloCtrl.text,
        pin: _pinCtrl.text,
      );
      if (mounted) setState(() => _resultado = r);
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        title: const Text('Acompanhar denúncia'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.canPop() ? context.pop() : context.go('/'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Informe o protocolo e o PIN recebidos ao registrar a denúncia. '
                      'Não é possível listar ou pesquisar denúncias sem esses dados.',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                    ),
                    const SizedBox(height: 28),
                    TextFormField(
                      controller: _protocoloCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Protocolo',
                        border: OutlineInputBorder(),
                      ),
                      textInputAction: TextInputAction.next,
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Informe o protocolo.';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _pinCtrl,
                      decoration: const InputDecoration(
                        labelText: 'PIN de acompanhamento',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Informe o PIN.';
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _loading ? null : _consultar,
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      child: _loading
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Consultar'),
                    ),
                    if (_resultado != null) ...[
                      const SizedBox(height: 36),
                      _ResultadoCard(consulta: _resultado!),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultadoCard extends StatelessWidget {
  const _ResultadoCard({required this.consulta});

  final AcompanhamentoPublicoConsulta consulta;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = StatusDenuncia.fromString(consulta.statusFirestore);
    final label = status?.labelPt ?? consulta.statusFirestore;
    final dataStr = consulta.updatedAt != null
        ? DateFormat("dd/MM/yyyy 'às' HH:mm", 'pt_BR').format(consulta.updatedAt!.toLocal())
        : '—';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Protocolo',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            SelectableText(
              consulta.protocolo,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 20),
            Text(
              'Situação',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            Text(label, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 20),
            Text(
              'Última atualização',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            Text(dataStr, style: Theme.of(context).textTheme.bodyLarge),
            if (consulta.resumoPublico != null) ...[
              const SizedBox(height: 20),
              Text(
                'Mensagem pública',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              SelectableText(consulta.resumoPublico!, style: Theme.of(context).textTheme.bodyLarge),
            ],
          ],
        ),
      ),
    );
  }
}

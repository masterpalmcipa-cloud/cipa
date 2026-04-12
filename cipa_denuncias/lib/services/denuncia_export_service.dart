import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/utils/date_utils.dart';
import '../models/denuncia.dart';
import '../models/denuncia_historico.dart';
import '../models/denuncia_nota_interna.dart';
import '../models/enums.dart';

/// Exportação no cliente (admin autenticado; dados já limitados ao tenant no app).
class DenunciaExportService {
  static final _df = DateFormat('dd/MM/yyyy HH:mm');

  static String csvLista(Iterable<Denuncia> items) {
    final rows = <List<String>>[
      [
        'protocolo',
        'criada_em',
        'status',
        'prioridade',
        'categoria',
        'tipo',
        'unidade',
        'local',
        'responsavel',
        'risco_compliance',
        'decisao_final',
        'motivo_encerramento',
        'resumo_mensagem',
      ],
    ];
    for (final d in items) {
      final resumo = d.mensagem.length > 200 ? '${d.mensagem.substring(0, 197)}...' : d.mensagem;
      rows.add([
        d.protocolo,
        formatDateTimePt(d.createdAt),
        d.status.labelPt,
        d.prioridade.labelPt,
        d.categoria.labelPt,
        d.tipo == TipoDenuncia.anonima ? 'anonima' : 'identificada',
        d.unidadeNome ?? '',
        d.local ?? '',
        d.responsavelAtribuicao ?? '',
        d.complianceRisco != null && d.complianceRisco!.isNotEmpty
            ? ClassificacaoRiscoCompliance.fromString(d.complianceRisco).labelPt
            : '',
        (d.decisaoFinal ?? '').replaceAll('\n', ' '),
        (d.motivoEncerramento ?? '').replaceAll('\n', ' '),
        resumo.replaceAll('\n', ' '),
      ]);
    }
    return const ListToCsvConverter().convert(rows);
  }

  static Future<Uint8List> pdfDenunciaIndividual({
    required Denuncia d,
    required List<DenunciaHistorico> historico,
    List<DenunciaNotaInterna> notasInternas = const [],
    String? nomeEmpresa,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (context) => [
          pw.Header(level: 0, child: pw.Text('Denúncia — ${d.protocolo}')),
          if (nomeEmpresa != null && nomeEmpresa.isNotEmpty)
            pw.Text('Empresa: $nomeEmpresa', style: pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 8),
          pw.Text('Registrada: ${formatDateTimePt(d.createdAt)}'),
          pw.Text('Status: ${d.status.labelPt} · Prioridade: ${d.prioridade.labelPt}'),
          if (d.responsavelAtribuicao != null && d.responsavelAtribuicao!.trim().isNotEmpty)
            pw.Text('Responsável (caso): ${d.responsavelAtribuicao}'),
          if (d.complianceRisco != null && d.complianceRisco!.isNotEmpty)
            pw.Text(
              'Risco: ${ClassificacaoRiscoCompliance.fromString(d.complianceRisco).labelPt}',
            ),
          if (d.decisaoFinal != null && d.decisaoFinal!.trim().isNotEmpty)
            pw.Text('Decisão/parecer: ${d.decisaoFinal}'),
          if (d.motivoEncerramento != null && d.motivoEncerramento!.trim().isNotEmpty)
            pw.Text('Motivo encerramento: ${d.motivoEncerramento}'),
          if (d.unidadeNome != null && d.unidadeNome!.isNotEmpty)
            pw.Text('Unidade: ${d.unidadeNome}'),
          if (d.local != null && d.local!.isNotEmpty) pw.Text('Local/setor: ${d.local}'),
          pw.Divider(),
          pw.Text('Descrição', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.Text(d.mensagem),
          pw.SizedBox(height: 16),
          pw.Text('Histórico de tratamento', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          ...historico.map(
            (h) => pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Text(
                '${_df.format(h.createdAt ?? DateTime.now())} — ${_labelTipo(h)} — ${h.observacao ?? h.novoStatus}',
                style: const pw.TextStyle(fontSize: 9),
              ),
            ),
          ),
          if (notasInternas.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('Notas internas (referência)', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            ...notasInternas.map(
              (n) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Text(
                  '${_df.format(n.createdAt ?? DateTime.now())}: ${n.texto}',
                  style: const pw.TextStyle(fontSize: 8),
                ),
              ),
            ),
          ],
        ],
      ),
    );
    return doc.save();
  }

  static String _labelTipo(DenunciaHistorico h) {
    switch (h.tipoEvento) {
      case HistoricoDenunciaTipo.andamento:
        return 'Andamento';
      case HistoricoDenunciaTipo.mudancaPrioridade:
        return 'Prioridade';
      case HistoricoDenunciaTipo.mudancaStatus:
        return 'Status';
      case HistoricoDenunciaTipo.mudancaGovernanca:
        return 'Governança';
    }
  }
}

class ListToCsvConverter {
  const ListToCsvConverter();

  String convert(List<List<String>> rows) {
    return rows.map((r) => r.map(_esc).join(',')).join('\n');
  }

  String _esc(String cell) {
    if (cell.contains(',') || cell.contains('"') || cell.contains('\n')) {
      return '"${cell.replaceAll('"', '""')}"';
    }
    return cell;
  }
}

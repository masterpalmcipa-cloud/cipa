import '../models/denuncia.dart';
import '../models/empresa.dart';
import '../models/enums.dart';

/// Monta o texto de alerta operacional (espelha lógica usada no backend).
class WhatsappAlertService {
  const WhatsappAlertService();

  String montarCorpoAlerta({
    required Empresa empresa,
    required Denuncia denuncia,
  }) {
    final template = empresa.templateWhatsappAlerta?.trim();
    if (template != null && template.isNotEmpty) {
      return _aplicarPlaceholders(template, empresa, denuncia);
    }
    return _corpoPadrao(empresa, denuncia);
  }

  String _aplicarPlaceholders(String tpl, Empresa empresa, Denuncia denuncia) {
    return tpl
        .replaceAll('{{empresa}}', empresa.nome)
        .replaceAll('{{protocolo}}', denuncia.protocolo)
        .replaceAll('{{categoria}}', denuncia.categoria.labelPt)
        .replaceAll('{{prioridade}}', denuncia.prioridade.labelPt)
        .replaceAll('{{tipo}}', denuncia.tipo == TipoDenuncia.anonima ? 'Anônima' : 'Identificada')
        .replaceAll('{{status}}', denuncia.status.labelPt);
  }

  String _corpoPadrao(Empresa empresa, Denuncia denuncia) {
    final buf = StringBuffer()
      ..writeln('🔔 Nova denúncia — ${empresa.nome}')
      ..writeln('Protocolo: ${denuncia.protocolo}')
      ..writeln('Categoria: ${denuncia.categoria.labelPt} | Prioridade: ${denuncia.prioridade.labelPt}')
      ..writeln('Tipo: ${denuncia.tipo == TipoDenuncia.anonima ? "Anônima" : "Identificada"}');
    if (denuncia.local != null && denuncia.local!.isNotEmpty) {
      buf.writeln('Local/setor: ${denuncia.local}');
    }
    buf.writeln('---');
    buf.writeln(
      denuncia.mensagem.length > 400 ? '${denuncia.mensagem.substring(0, 400)}…' : denuncia.mensagem,
    );
    return buf.toString();
  }
}

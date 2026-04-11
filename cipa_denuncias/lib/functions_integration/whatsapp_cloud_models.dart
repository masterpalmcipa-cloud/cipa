// Modelos alinhados à WhatsApp Business Cloud API (camada de integração).
// Uso principal: backend (Cloud Functions).

/// Corpo de envio de mensagem de texto (Graph API v18+).
class WhatsappTextMessageBody {
  const WhatsappTextMessageBody({
    required this.to,
    required this.type,
    required this.text,
  });

  final String to;
  final String type;
  final WhatsappTextPayload text;

  Map<String, dynamic> toJson() => {
        'messaging_product': 'whatsapp',
        'to': to,
        'type': type,
        'text': text.toJson(),
      };
}

class WhatsappTextPayload {
  const WhatsappTextPayload({this.previewUrl = false, required this.body});

  final bool previewUrl;
  final String body;

  Map<String, dynamic> toJson() => {
        'preview_url': previewUrl,
        'body': body,
      };
}

/// Template message (nome aprovado no WhatsApp Business).
class WhatsappTemplateMessageBody {
  const WhatsappTemplateMessageBody({
    required this.to,
    required this.templateName,
    required this.languageCode,
    this.components,
  });

  final String to;
  final String templateName;
  final String languageCode;
  final List<Map<String, dynamic>>? components;

  Map<String, dynamic> toJson() => {
        'messaging_product': 'whatsapp',
        'to': to,
        'type': 'template',
        'template': {
          'name': templateName,
          'language': {'code': languageCode},
          if (components != null) 'components': components,
        },
      };
}

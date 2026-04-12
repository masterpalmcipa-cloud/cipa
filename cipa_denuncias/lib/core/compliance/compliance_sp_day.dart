import 'package:timezone/timezone.dart' as tz;

/// Dia civil em [America/Sao_Paulo], alinhado ao agregado server-side (Cloud Functions).
class ComplianceSpDay {
  ComplianceSpDay._();

  static const String _locationName = 'America/Sao_Paulo';

  static tz.Location get _loc => tz.getLocation(_locationName);

  static String dayKeyFromUtcMs(int ms) {
    final t = tz.TZDateTime.fromMillisecondsSinceEpoch(_loc, ms);
    return '${t.year.toString().padLeft(4, '0')}-'
        '${t.month.toString().padLeft(2, '0')}-'
        '${t.day.toString().padLeft(2, '0')}';
  }

  static String dayKeyFromDateTime(DateTime d) {
    final t = tz.TZDateTime.from(d, _loc);
    return '${t.year.toString().padLeft(4, '0')}-'
        '${t.month.toString().padLeft(2, '0')}-'
        '${t.day.toString().padLeft(2, '0')}';
  }

  /// Dias civis SP inclusivos entre os instantes [start] e [end] (recorte usado para somar agregados).
  static List<String> inclusiveDayKeysBetween(DateTime start, DateTime end) {
    final a = tz.TZDateTime.from(start, _loc);
    final b = tz.TZDateTime.from(end, _loc);
    var cur = tz.TZDateTime(_loc, a.year, a.month, a.day);
    final last = tz.TZDateTime(_loc, b.year, b.month, b.day);
    final out = <String>[];
    while (!cur.isAfter(last)) {
      out.add(
        '${cur.year.toString().padLeft(4, '0')}-'
        '${cur.month.toString().padLeft(2, '0')}-'
        '${cur.day.toString().padLeft(2, '0')}',
      );
      cur = cur.add(const Duration(days: 1));
    }
    return out;
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

DateTime? timestampToDateTime(dynamic value) {
  if (value == null) return null;
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}

String formatDateTimePt(DateTime? d) {
  if (d == null) return '—';
  return DateFormat("dd/MM/yyyy HH:mm", 'pt_BR').format(d);
}

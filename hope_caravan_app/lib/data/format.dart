import 'dart:convert';
import 'dart:math';

String localDate(DateTime d) {
  final local = d.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

String timestampIso(DateTime d) => d.toUtc().toIso8601String();

DateTime? parseTimestamp(Object? value) {
  if (value == null) return null;
  final text = value.toString();
  if (text.isEmpty) return null;
  return DateTime.tryParse(text)?.toLocal();
}

String newId(String prefix) {
  final n = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final r = Random().nextInt(0xFFFFF).toRadixString(36);
  return '$prefix-$n$r';
}

double? asDouble(Object? value) {
  if (value == null) return null;
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

int? asInt(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is double) return value.round();
  if (value is num) return value.toInt();
  return int.tryParse(value.toString());
}

String? asString(Object? value) {
  if (value == null) return null;
  final text = value.toString();
  if (text.isEmpty || text == 'null') return null;
  return text;
}

bool asBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final text = value?.toString().toLowerCase();
  return text == 'true' || text == '1' || text == 'yes';
}

int boolInt(bool value) => value ? 1 : 0;

List<String> asStringList(Object? value) {
  if (value == null) return const [];
  if (value is List) {
    return value.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
  }
  final text = value.toString().trim();
  if (text.isEmpty) return const [];
  try {
    final decoded = jsonDecode(text);
    if (decoded is List) {
      return decoded.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
    }
  } catch (_) {
    // Fall through to a comma-separated legacy value.
  }
  return text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
}

String encodeStringList(List<String> values) => jsonEncode(values);

Map<String, Object?> copyRow(Map<String, Object?> row) => Map<String, Object?>.from(row);

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/format.dart';
import '../data/repository.dart';

class SyncReport {
  const SyncReport({
    required this.configured,
    required this.pushed,
    required this.failed,
    required this.messageEn,
    required this.messageAr,
  });

  final bool configured;
  final int pushed;
  final int failed;
  final String messageEn;
  final String messageAr;
}

/// Pushes the offline queue to Supabase PostgREST when a project URL and anon
/// key are compiled in with --dart-define. With no key, the queue stays on
/// the device and the user is told why.
class SyncService {
  SyncService({
    http.Client? client,
    String? url,
    String? anonKey,
  })  : _client = client ?? http.Client(),
        _url = url ?? const String.fromEnvironment('SUPABASE_URL'),
        _anonKey = anonKey ?? const String.fromEnvironment('SUPABASE_ANON_KEY');

  final http.Client _client;
  final String _url;
  final String _anonKey;

  static const _boolColumns = {
    'lab_results': ['notified', 'acknowledged'],
    'nutrition': ['oedema', 'referred_to_otp', 'referred_to_sfp', 'needs_inpatient'],
    'users': ['active'],
  };

  bool get configured => _url.trim().isNotEmpty && _anonKey.trim().isNotEmpty;

  Future<SyncReport> push(HopeRepository repo) async {
    final pending = await repo.pendingSync();
    if (!configured) {
      return SyncReport(
        configured: false,
        pushed: 0,
        failed: 0,
        messageEn: 'Supabase is not configured. ${pending.length} change(s) stay on this device.',
        messageAr: 'سوبابيس غير مُعد. ${pending.length} تغيير باقٍ على هذا الجهاز.',
      );
    }
    var pushed = 0;
    var failed = 0;
    String? lastError;
    for (final row in pending) {
      final id = row['id'].toString();
      final table = row['table_name'].toString();
      try {
        final payload = _payload(table, row['payload']?.toString());
        final uri = Uri.parse('${_url.replaceAll(RegExp(r'/+$'), '')}/rest/v1/$table?on_conflict=id');
        final response = await _client.post(
          uri,
          headers: {
            'apikey': _anonKey,
            'Authorization': 'Bearer $_anonKey',
            'Content-Type': 'application/json',
            'Prefer': 'resolution=merge-duplicates,return=minimal',
          },
          body: jsonEncode(payload),
        );
        if (response.statusCode >= 200 && response.statusCode < 300) {
          await repo.markSynced(id);
          pushed++;
        } else {
          failed++;
          lastError = 'HTTP ${response.statusCode}: ${response.body}';
          await repo.markSyncError(id, lastError);
        }
      } catch (error) {
        failed++;
        lastError = error.toString();
        await repo.markSyncError(id, lastError);
      }
    }
    if (failed == 0) {
      return SyncReport(
        configured: true,
        pushed: pushed,
        failed: 0,
        messageEn: 'Synced $pushed change(s).',
        messageAr: 'تمت مزامنة $pushed تغيير.',
      );
    }
    final hint = (lastError ?? '').contains('row-level security') || (lastError ?? '').contains('42501')
        ? ' Row level security rejected the key. See the README pilot policies.'
        : '';
    return SyncReport(
      configured: true,
      pushed: pushed,
      failed: failed,
      messageEn: 'Synced $pushed, failed $failed.$hint',
      messageAr: 'نجحت $pushed وفشلت $failed.$hint',
    );
  }

  Map<String, Object?> _payload(String table, String? raw) {
    final decoded = raw == null || raw.isEmpty ? <String, Object?>{} : Map<String, Object?>.from(jsonDecode(raw) as Map);
    decoded.remove('quantity_available');
    final flags = _boolColumns[table] ?? const [];
    for (final column in flags) {
      if (decoded.containsKey(column)) decoded[column] = asBool(decoded[column]);
    }
    return decoded;
  }
}

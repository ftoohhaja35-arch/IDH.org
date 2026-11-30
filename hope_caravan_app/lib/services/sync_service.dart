import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/format.dart';
import '../data/repository.dart';
import '../data/sync_codec.dart';
import 'supabase_settings.dart';

const kDefaultSupabaseUrl = 'https://bwgrlxgemodeeidtqljp.supabase.co';
const kDefaultSupabaseAnonKey =
    'sb_publishable_7SpH6FAJw-zfRBmOExE4iQ_FfCGkJia';

class SyncReport {
  const SyncReport({
    required this.configured,
    required this.pushed,
    required this.failed,
    required this.pulled,
    required this.skipped,
    required this.offline,
    required this.reachedServer,
    required this.messageEn,
    required this.messageAr,
    this.finishedAt,
    this.rawError,
  });

  final bool configured;
  final int pushed;
  final int failed;
  final int pulled;
  final int skipped;
  final bool offline;
  final bool reachedServer;
  final String messageEn;
  final String messageAr;
  final DateTime? finishedAt;
  final String? rawError;
}

class SyncProbe {
  const SyncProbe({
    required this.reachable,
    required this.readable,
    this.healthCode,
    this.restCode,
    this.error,
  });

  final bool reachable;
  final bool readable;
  final int? healthCode;
  final int? restCode;
  final String? error;
}

class SyncRequestException implements Exception {
  SyncRequestException(this.statusCode, this.body);

  final int statusCode;
  final String body;

  @override
  String toString() => 'HTTP $statusCode: ${_clip(body)}';
}

/// Offline-first sync with Supabase PostgREST.
///
/// The compiled project is the HOPE caravan database. `--dart-define` replaces
/// it at build time, and an Admin can replace it again from the sync screen.
/// With no network the queue stays on the device.
class SyncService {
  SyncService({
    http.Client? client,
    SupabaseSettingsStore? settings,
    String? url,
    String? anonKey,
  })  : _client = client ?? http.Client(),
        _settings = settings ?? PrefsSupabaseSettingsStore(),
        _url = url ?? compiledUrl,
        _anonKey = anonKey ?? compiledAnonKey;

  final http.Client _client;
  final SupabaseSettingsStore _settings;
  String _url;
  String _anonKey;
  bool _usingOverride = false;

  static const envUrl = String.fromEnvironment('SUPABASE_URL');
  static const envAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const probeTimeout = Duration(seconds: 8);
  static const dataTimeout = Duration(seconds: 20);
  static const _pageSize = 1000;

  static String get compiledUrl {
    final fromEnv = envUrl.trim();
    return fromEnv.isEmpty ? kDefaultSupabaseUrl : fromEnv;
  }

  static String get compiledAnonKey {
    final fromEnv = envAnonKey.trim();
    return fromEnv.isEmpty ? kDefaultSupabaseAnonKey : fromEnv;
  }

  String get url => _url;
  String get anonKey => _anonKey;
  bool get usingOverride => _usingOverride;
  bool get configured => _url.trim().isNotEmpty && _anonKey.trim().isNotEmpty;

  String? validateSettings(String url, String anonKey) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return 'url';
    final key = anonKey.trim();
    if (key.isEmpty) return 'key';
    final lower = key.toLowerCase();
    if (lower.startsWith('sb_secret') || lower.contains('service_role')) {
      return 'secret';
    }
    return null;
  }

  Future<void> restoreSettings() async {
    final saved = await _settings.read();
    final savedUrl = saved.url?.trim() ?? '';
    final savedKey = saved.anonKey?.trim() ?? '';
    if (savedUrl.isNotEmpty) _url = savedUrl;
    if (savedKey.isNotEmpty) _anonKey = savedKey;
    _usingOverride = savedUrl.isNotEmpty || savedKey.isNotEmpty;
  }

  Future<void> saveSettings({
    required String url,
    required String anonKey,
  }) async {
    final problem = validateSettings(url, anonKey);
    if (problem != null) {
      throw StateError(problem);
    }
    final trimmedUrl = url.trim();
    final trimmedKey = anonKey.trim();
    await _settings.write(url: trimmedUrl, anonKey: trimmedKey);
    _url = trimmedUrl;
    _anonKey = trimmedKey;
    _usingOverride = true;
  }

  Future<void> resetSettings() async {
    await _settings.clear();
    _url = compiledUrl;
    _anonKey = compiledAnonKey;
    _usingOverride = false;
  }

  Future<bool> isReachable() async {
    if (!configured) return false;
    try {
      final response = await _client
          .get(_healthUri(), headers: _headers())
          .timeout(probeTimeout);
      return response.statusCode > 0 && response.statusCode < 500;
    } catch (_) {
      return false;
    }
  }

  /// Health check plus a one-row read. Does not write.
  Future<SyncProbe> testConnection() async {
    if (!configured) {
      return const SyncProbe(
        reachable: false,
        readable: false,
        error: 'unconfigured',
      );
    }
    try {
      final health = await _client
          .get(_healthUri(), headers: _headers())
          .timeout(probeTimeout);
      if (health.statusCode >= 500) {
        return SyncProbe(
          reachable: false,
          readable: false,
          healthCode: health.statusCode,
        );
      }
      final rest = await _client
          .get(
            _tableUri('patients', const {'select': 'id', 'limit': '1'}),
            headers: _headers(),
          )
          .timeout(probeTimeout);
      final readable = rest.statusCode >= 200 && rest.statusCode < 300;
      return SyncProbe(
        reachable: true,
        readable: readable,
        healthCode: health.statusCode,
        restCode: rest.statusCode,
        error: readable ? null : _clip(rest.body),
      );
    } catch (error) {
      return SyncProbe(
        reachable: false,
        readable: false,
        error: error.toString(),
      );
    }
  }

  Future<SyncReport> synchronize(HopeRepository repo) async {
    final waiting = (await repo.pendingSync()).length;
    if (!configured) return _unconfigured(waiting);
    if (!await isReachable()) return _offline(waiting, pushed: 0);
    final uploaded = await push(repo);
    if (uploaded.offline) return uploaded;
    final downloaded = await pull(repo);
    final reached = uploaded.reachedServer || downloaded.reachedServer;
    DateTime? finished;
    if (reached) {
      finished = DateTime.now().toUtc();
      await repo.setMeta('last_sync_at', timestampIso(finished));
    }
    final rawError = [
      uploaded.rawError,
      downloaded.rawError,
    ].whereType<String>().where((item) => item.isNotEmpty).join(' ');
    if (downloaded.offline) {
      final still = (await repo.pendingSync()).length;
      return _offline(
        still,
        pushed: uploaded.pushed,
        pulled: downloaded.pulled,
        failed: uploaded.failed + downloaded.failed,
        reachedServer: reached,
        dropped: true,
        finishedAt: finished,
        rawError: rawError,
      );
    }
    return _summary(
      pushed: uploaded.pushed,
      failed: uploaded.failed + downloaded.failed,
      pulled: downloaded.pulled,
      skipped: downloaded.skipped,
      lastError: rawError,
      reachedServer: reached,
      finishedAt: finished,
    );
  }

  Future<SyncReport> push(HopeRepository repo) async {
    final pending = await repo.pendingSync();
    if (!configured) return _unconfigured(pending.length);
    var pushed = 0;
    var failed = 0;
    var reached = false;
    String? lastError;
    for (final row in pending) {
      final id = row['id']?.toString() ?? '';
      final table = row['table_name']?.toString() ?? '';
      final recordId = row['record_id']?.toString() ?? '';
      final operation =
          (row['operation']?.toString() ?? 'UPDATE').toUpperCase();
      if (id.isEmpty || table.isEmpty || recordId.isEmpty) {
        failed++;
        lastError = 'Queue row is missing id, table, or record.';
        if (id.isNotEmpty) await repo.markSyncError(id, lastError);
        continue;
      }
      try {
        final response = operation == 'DELETE'
            ? await _client
                .delete(
                  _tableUri(table, {'id': 'eq.$recordId'}),
                  headers: _headers(prefer: 'return=minimal'),
                )
                .timeout(dataTimeout)
            : await _client
                .post(
                  _tableUri(table, const {'on_conflict': 'id'}),
                  headers: _headers(
                    json: true,
                    prefer: 'resolution=merge-duplicates,return=minimal',
                  ),
                  body: jsonEncode(
                    _pushBody(table, row['payload']?.toString()),
                  ),
                )
                .timeout(dataTimeout);
        reached = true;
        if (response.statusCode >= 200 && response.statusCode < 300) {
          await repo.markSynced(id);
          pushed++;
        } else if (kOptionalSyncTables.contains(table) &&
            isMissingRemoteTable(response.statusCode, response.body)) {
          lastError = 'Remote table $table is not migrated yet.';
        } else {
          failed++;
          lastError = SyncRequestException(
            response.statusCode,
            response.body,
          ).toString();
          await repo.markSyncError(id, lastError);
        }
      } catch (error) {
        if (isConnectivityFailure(error)) {
          return _offline(
            pending.length - pushed,
            pushed: pushed,
            failed: failed,
            reachedServer: reached,
            dropped: true,
          );
        }
        failed++;
        lastError = error.toString();
        await repo.markSyncError(id, _clip(lastError));
      }
    }
    return _summary(
      pushed: pushed,
      failed: failed,
      pulled: 0,
      skipped: 0,
      lastError: lastError,
      reachedServer: reached,
    );
  }

  Future<SyncReport> pull(HopeRepository repo) async {
    if (!configured) return _unconfigured(0);
    var pulled = 0;
    var skipped = 0;
    var failed = 0;
    var reached = false;
    String? lastError;
    for (final table in kSyncTables) {
      List<Map<String, Object?>> remoteRows;
      try {
        remoteRows = await _fetchTable(table);
        reached = true;
      } catch (error) {
        if (isConnectivityFailure(error)) {
          return SyncReport(
            configured: true,
            pushed: 0,
            failed: failed,
            pulled: pulled,
            skipped: skipped,
            offline: true,
            reachedServer: reached,
            messageEn: 'Connection dropped while downloading.',
            messageAr: 'انقطع الاتصال أثناء التنزيل.',
            rawError: lastError,
          );
        }
        reached = true;
        if (kOptionalSyncTables.contains(table) &&
            error is SyncRequestException &&
            isMissingRemoteTable(error.statusCode, error.body)) {
          continue;
        }
        failed++;
        lastError = error.toString();
        continue;
      }
      // Merge by id. An empty server list, a partial page, or a row the
      // server has never seen must not delete anything on the device.
      // Unsynced local edits are kept even when the server copy is newer.
      for (final remote in remoteRows) {
        final id = remote['id']?.toString() ?? '';
        if (id.isEmpty) {
          skipped++;
          continue;
        }
        try {
          final local = await repo.findRow(table, id);
          final pendingLocal = await repo.hasUnsyncedChange(table, id);
          final decision = decideRemoteApply(
            tracksUpdatedAt: kTracksUpdatedAt.contains(table),
            localExists: local != null,
            pendingLocal: pendingLocal,
            localUpdatedAt: parseTimestamp(local?['updated_at']),
            remoteUpdatedAt: parseTimestamp(remote['updated_at']),
          );
          if (decision == RemoteApply.keepLocal) {
            skipped++;
            continue;
          }
          await repo.applyRemote(
            table,
            mergeRemoteRow(table: table, remote: remote, local: local),
          );
          pulled++;
        } catch (error) {
          failed++;
          lastError = error.toString();
        }
      }
    }
    return _summary(
      pushed: 0,
      failed: failed,
      pulled: pulled,
      skipped: skipped,
      lastError: lastError,
      reachedServer: reached,
    );
  }

  Future<List<Map<String, Object?>>> _fetchTable(String table) async {
    final rows = <Map<String, Object?>>[];
    var start = 0;
    while (start < 50000) {
      final response = await _client.get(
        _tableUri(table, const {'select': '*'}),
        headers: {
          ..._headers(),
          'Range-Unit': 'items',
          'Range': '$start-${start + _pageSize - 1}',
        },
      ).timeout(dataTimeout);
      if (response.statusCode == 416) break;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SyncRequestException(response.statusCode, response.body);
      }
      final decoded =
          response.body.isEmpty ? const <Object?>[] : jsonDecode(response.body);
      if (decoded is! List || decoded.isEmpty) break;
      for (final item in decoded) {
        if (item is Map) {
          rows.add(item.map((key, value) => MapEntry(key.toString(), value)));
        }
      }
      if (decoded.length < _pageSize) break;
      start += _pageSize;
    }
    return rows;
  }

  Map<String, Object?> _pushBody(String table, String? raw) {
    if (raw == null || raw.isEmpty) return payloadForPush(table, const {});
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('Sync payload is not an object');
    }
    return payloadForPush(
      table,
      decoded.map((key, value) => MapEntry(key.toString(), value)),
    );
  }

  Uri _healthUri() => Uri.parse('${_base()}/auth/v1/health');

  Uri _tableUri(String table, Map<String, String> query) {
    return Uri.parse('${_base()}/rest/v1/$table')
        .replace(queryParameters: query);
  }

  String _base() => _url.trim().replaceAll(RegExp(r'/+$'), '');

  Map<String, String> _headers({bool json = false, String? prefer}) {
    return {
      'apikey': _anonKey,
      'Authorization': 'Bearer $_anonKey',
      'Accept': 'application/json',
      if (json) 'Content-Type': 'application/json',
      if (prefer != null) 'Prefer': prefer,
    };
  }

  SyncReport _unconfigured(int waiting) {
    return SyncReport(
      configured: false,
      pushed: 0,
      failed: 0,
      pulled: 0,
      skipped: 0,
      offline: false,
      reachedServer: false,
      messageEn:
          'Supabase is not configured. $waiting change(s) stay on this device.',
      messageAr: 'سوبابيس غير مُعد. $waiting تغيير باقٍ على هذا الجهاز.',
    );
  }

  SyncReport _offline(
    int waiting, {
    required int pushed,
    int pulled = 0,
    int failed = 0,
    bool reachedServer = false,
    bool dropped = false,
    DateTime? finishedAt,
    String? rawError,
  }) {
    final messageEn = dropped
        ? 'Sent $pushed, then the connection dropped. $waiting change(s) stay on this device.'
        : 'No connection. $waiting change(s) stay on this device.';
    final messageAr = dropped
        ? 'أُرسل $pushed ثم انقطع الاتصال. $waiting تغيير باقٍ على هذا الجهاز.'
        : 'لا يوجد اتصال. $waiting تغيير باقٍ على هذا الجهاز.';
    return SyncReport(
      configured: true,
      pushed: pushed,
      failed: failed,
      pulled: pulled,
      skipped: 0,
      offline: true,
      reachedServer: reachedServer,
      messageEn: messageEn,
      messageAr: messageAr,
      finishedAt: finishedAt,
      rawError: rawError,
    );
  }

  SyncReport _summary({
    required int pushed,
    required int failed,
    required int pulled,
    required int skipped,
    required bool reachedServer,
    String? lastError,
    DateTime? finishedAt,
  }) {
    final hint = _securityHint(lastError);
    if (failed == 0) {
      return SyncReport(
        configured: true,
        pushed: pushed,
        failed: 0,
        pulled: pulled,
        skipped: skipped,
        offline: false,
        reachedServer: reachedServer,
        messageEn: 'Synced $pushed up and $pulled down.',
        messageAr: 'رُفع $pushed وسُحب $pulled.',
        finishedAt: finishedAt,
        rawError: lastError,
      );
    }
    return SyncReport(
      configured: true,
      pushed: pushed,
      failed: failed,
      pulled: pulled,
      skipped: skipped,
      offline: false,
      reachedServer: reachedServer,
      messageEn: 'Synced $pushed up and $pulled down, failed $failed.$hint',
      messageAr: 'رُفع $pushed وسُحب $pulled وفشل $failed.$hint',
      finishedAt: finishedAt,
      rawError: lastError,
    );
  }
}

/// PostgREST answers a missing relation with 404 / PGRST205 / 42P01.
/// Skipping that table lets the original eight tables keep syncing.
bool isMissingRemoteTable(int statusCode, String body) {
  final text = body.toLowerCase();
  if (text.contains('pgrst205') || text.contains('42p01')) return true;
  if (statusCode == 404 &&
      (text.contains('could not find') ||
          text.contains('does not exist') ||
          text.contains('schema cache'))) {
    return true;
  }
  return false;
}

bool isConnectivityFailure(Object error) {
  if (error is TimeoutException || error is http.ClientException) {
    return true;
  }
  final text = error.toString().toLowerCase();
  return text.contains('socketexception') ||
      text.contains('failed host lookup') ||
      text.contains('network is unreachable') ||
      text.contains('connection refused') ||
      text.contains('connection reset') ||
      text.contains('timed out');
}

String _securityHint(String? error) {
  final text = error ?? '';
  if (text.contains('row-level security') ||
      text.contains('42501') ||
      text.contains('permission denied')) {
    return ' Row level security rejected the key. See the README pilot policies.';
  }
  return '';
}

String _clip(String value) {
  final compact = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (compact.length <= 300) return compact;
  return '${compact.substring(0, 300)}…';
}

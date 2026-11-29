import 'format.dart';
import 'hope_store.dart';

/// Push order. Later tables reference earlier ones.
///
/// `lab_results`, `nutrition`, `referrals` and `pharmacy_stock` share a rank:
/// they depend on visits (and stock does not depend on the others).
/// `pharmacy_dispensing` depends on both a visit and a stock row, so it is last.
const kSyncTables = <String>[
  'users',
  'patients',
  'visits',
  'lab_results',
  'nutrition',
  'referrals',
  'pharmacy_stock',
  'pharmacy_dispensing',
];

const kSyncRank = <String, int>{
  'users': 0,
  'patients': 1,
  'visits': 2,
  'lab_results': 3,
  'nutrition': 3,
  'referrals': 3,
  'pharmacy_stock': 3,
  'pharmacy_dispensing': 4,
};

/// SQLite stores these as 0/1. Postgres stores them as BOOLEAN.
const kBoolColumns = <String, List<String>>{
  'lab_results': ['notified', 'acknowledged'],
  'nutrition': [
    'oedema',
    'referred_to_otp',
    'referred_to_sfp',
    'needs_inpatient',
  ],
  'users': ['active'],
};

const kTracksUpdatedAt = <String>{
  'patients',
  'visits',
  'pharmacy_stock',
  'referrals',
};

/// HTTP failures are retried. After this many attempts the row stays `error`
/// so a permanent rejection cannot spin forever. Connectivity drops do not
/// increment the counter.
const kMaxSyncRetries = 8;

int syncRank(String table) => kSyncRank[table] ?? 99;

bool isRetryableQueueRow(Object? status, Object? retryCount) {
  if (status == 'pending') return true;
  if (status == 'error') return (asInt(retryCount) ?? 0) < kMaxSyncRetries;
  return false;
}

/// A local edit that has not been accepted by the server. Includes rows that
/// have exhausted retries, so a pull cannot clobber them.
bool queueBlocksPull(Object? status) =>
    status == 'pending' || status == 'error';

List<Map<String, Object?>> orderSyncQueue(List<Map<String, Object?>> rows) {
  final copy = [...rows];
  copy.sort((a, b) {
    final rank = syncRank('${a['table_name']}')
        .compareTo(syncRank('${b['table_name']}'));
    if (rank != 0) return rank;
    final created = '${a['created_at']}'.compareTo('${b['created_at']}');
    if (created != 0) return created;
    final table = '${a['table_name']}'.compareTo('${b['table_name']}');
    if (table != 0) return table;
    return '${a['id']}'.compareTo('${b['id']}');
  });
  return copy;
}

/// JSON body for PostgREST. Omits the generated stock column and sends real
/// JSON booleans instead of SQLite 0/1.
Map<String, Object?> payloadForPush(String table, Map<String, Object?> row) {
  final decoded = Map<String, Object?>.from(row);
  decoded.remove('quantity_available');
  final flags = kBoolColumns[table] ?? const <String>[];
  for (final column in flags) {
    if (!decoded.containsKey(column) || decoded[column] == null) continue;
    decoded[column] = asBool(decoded[column]);
  }
  return decoded;
}

/// SQLite row from a PostgREST object. Booleans come back as 0/1 and
/// `quantity_available` is recomputed, even when the server sent a value.
Map<String, Object?> rowForLocal(String table, Map<String, Object?> row) {
  final decoded = Map<String, Object?>.from(row);
  final flags = kBoolColumns[table] ?? const <String>[];
  for (final column in flags) {
    if (!decoded.containsKey(column) || decoded[column] == null) continue;
    decoded[column] = asBool(decoded[column]) ? 1 : 0;
  }
  if (table == 'pharmacy_stock') {
    final received = asInt(decoded['quantity_in']) ?? 0;
    final issued = asInt(decoded['quantity_out']) ?? 0;
    decoded['quantity_available'] = received - issued;
  }
  return projectRow(table, decoded);
}

enum RemoteApply { apply, keepLocal }

/// Last-write-wins on `updated_at`. Unsynced local edits always win.
/// Tables without `updated_at` are replaced (INSERT OR REPLACE) unless a
/// local edit is still queued.
RemoteApply decideRemoteApply({
  required bool tracksUpdatedAt,
  required bool localExists,
  required bool pendingLocal,
  DateTime? localUpdatedAt,
  DateTime? remoteUpdatedAt,
}) {
  if (pendingLocal) return RemoteApply.keepLocal;
  if (!localExists) return RemoteApply.apply;
  if (!tracksUpdatedAt) return RemoteApply.apply;
  if (remoteUpdatedAt == null) return RemoteApply.keepLocal;
  if (localUpdatedAt == null || !remoteUpdatedAt.isBefore(localUpdatedAt)) {
    return RemoteApply.apply;
  }
  return RemoteApply.keepLocal;
}

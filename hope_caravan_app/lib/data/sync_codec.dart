import 'format.dart';
import 'hope_store.dart';

/// Push order. Later tables reference earlier ones.
///
/// `lab_results`, `nutrition`, `referrals` and `pharmacy_stock` share a rank:
/// they depend on visits (and stock does not depend on the others).
/// `pharmacy_dispensing` depends on both a visit and a stock row, so it is last.
const kSyncTables = <String>[
  'organizations',
  'system_settings',
  'users',
  'patients',
  'visits',
  'lab_results',
  'nutrition',
  'referrals',
  'pharmacy_stock',
  'pharmacy_dispensing',
  'financial_records',
  'medical_directives',
  'medical_reports',
];

/// Organizations and settings come before users (a user may point at an org).
/// Financial rows have no foreign key, but they follow the clinical tables.
const kSyncRank = <String, int>{
  'organizations': 0,
  'system_settings': 1,
  'users': 2,
  'patients': 3,
  'visits': 4,
  'lab_results': 5,
  'nutrition': 5,
  'referrals': 5,
  'pharmacy_stock': 5,
  'pharmacy_dispensing': 6,
  'financial_records': 7,
  'medical_directives': 8,
  'medical_reports': 8,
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
  'organizations': ['show_hope_cobrand', 'is_primary'],
  'system_settings': [
    'module_clinic',
    'module_pharmacy',
    'module_lab',
    'module_nutrition',
    'module_referrals',
    'module_donor_report',
    'auto_sync_on_write',
  ],
};

const kTracksUpdatedAt = <String>{
  'patients',
  'visits',
  'pharmacy_stock',
  'referrals',
  'organizations',
  'system_settings',
  'financial_records',
  'medical_directives',
  'medical_reports',
};

/// Tables added in V1.2. A server that has not run the migration answers
/// these with "relation does not exist". Sync skips them and keeps going.
const kOptionalSyncTables = <String>{
  'organizations',
  'system_settings',
  'financial_records',
  'medical_directives',
  'medical_reports',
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

bool _isDeleteOp(Map<String, Object?> row) =>
    (row['operation']?.toString() ?? '').toUpperCase() == 'DELETE';

List<Map<String, Object?>> orderSyncQueue(List<Map<String, Object?>> rows) {
  final copy = [...rows];
  copy.sort((a, b) {
    // Upserts follow dependency order (parent first). Deletes reverse it so
    // a visit is gone before its patient, and a dispense before its visit.
    final rank = _isDeleteOp(a) && _isDeleteOp(b)
        ? syncRank('${b['table_name']}').compareTo(syncRank('${a['table_name']}'))
        : syncRank('${a['table_name']}').compareTo(syncRank('${b['table_name']}'));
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

/// Applies a remote row onto the local one.
///
/// Columns the server did not send stay as they are locally. That keeps
/// `users.organization_id` when an older database is still missing the column.
/// `quantity_available` is always taken from the recomputed local value.
Map<String, Object?> mergeRemoteRow({
  required String table,
  required Map<String, Object?> remote,
  Map<String, Object?>? local,
}) {
  final normalized = rowForLocal(table, remote);
  if (local == null) return normalized;
  final merged = Map<String, Object?>.from(projectRow(table, local));
  final columns = kTableColumns[table] ?? const <String>[];
  for (final column in columns) {
    final recomputed = table == 'pharmacy_stock' && column == 'quantity_available';
    if (remote.containsKey(column) || recomputed) {
      merged[column] = normalized[column];
    }
  }
  return merged;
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

import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models/settings.dart';
import '../security/seed_accounts.dart';

/// Statements applied when a V1 device database opens as V2.
///
/// `users.organization_id` is added separately because SQLite cannot
/// `ADD COLUMN IF NOT EXISTS` on the versions this app still supports.
const kSqliteV2Statements = <String>[
  '''
CREATE TABLE IF NOT EXISTS organizations (
  id TEXT PRIMARY KEY,
  name_en TEXT NOT NULL,
  name_ar TEXT NOT NULL,
  short_code TEXT NOT NULL,
  subtitle_en TEXT,
  subtitle_ar TEXT,
  primary_color TEXT NOT NULL DEFAULT '#0D47A1',
  secondary_color TEXT NOT NULL DEFAULT '#00A651',
  logo_data TEXT,
  contact_email TEXT,
  contact_phone TEXT,
  partnership_status TEXT NOT NULL DEFAULT 'Active' CHECK (partnership_status IN ('Active', 'Pilot', 'Inactive')),
  show_hope_cobrand INTEGER NOT NULL DEFAULT 1,
  is_primary INTEGER NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
)
''',
  '''
CREATE TABLE IF NOT EXISTS system_settings (
  id TEXT PRIMARY KEY,
  app_name_en TEXT NOT NULL,
  app_name_ar TEXT NOT NULL,
  default_language TEXT NOT NULL DEFAULT 'ar' CHECK (default_language IN ('ar', 'en')),
  sites_json TEXT NOT NULL,
  module_clinic INTEGER NOT NULL DEFAULT 1,
  module_pharmacy INTEGER NOT NULL DEFAULT 1,
  module_lab INTEGER NOT NULL DEFAULT 1,
  module_nutrition INTEGER NOT NULL DEFAULT 1,
  module_referrals INTEGER NOT NULL DEFAULT 1,
  module_donor_report INTEGER NOT NULL DEFAULT 1,
  epidemic_alert_threshold INTEGER NOT NULL DEFAULT 5 CHECK (epidemic_alert_threshold >= 1),
  low_stock_threshold INTEGER NOT NULL DEFAULT 20 CHECK (low_stock_threshold >= 0),
  expiry_warning_days INTEGER NOT NULL DEFAULT 60 CHECK (expiry_warning_days >= 1),
  auto_sync_on_write INTEGER NOT NULL DEFAULT 1,
  currency TEXT NOT NULL DEFAULT 'USD' CHECK (currency IN ('USD', 'SDG', 'EUR')),
  grant_code TEXT,
  primary_donor TEXT,
  total_allocated_budget REAL NOT NULL DEFAULT 0 CHECK (total_allocated_budget >= 0),
  financial_officer TEXT,
  bank_details TEXT,
  active_organization_id TEXT,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
)
''',
  '''
CREATE TABLE IF NOT EXISTS financial_records (
  id TEXT PRIMARY KEY,
  kind TEXT NOT NULL CHECK (kind IN ('inflow', 'expense')),
  category TEXT NOT NULL,
  amount REAL NOT NULL CHECK (amount >= 0),
  currency TEXT NOT NULL DEFAULT 'USD' CHECK (currency IN ('USD', 'SDG', 'EUR')),
  record_date TEXT NOT NULL,
  site TEXT,
  organization_id TEXT,
  partner_name TEXT,
  reference_no TEXT,
  notes TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
)
''',
  'CREATE INDEX IF NOT EXISTS idx_users_org ON users (organization_id)',
  'CREATE INDEX IF NOT EXISTS idx_org_code ON organizations (short_code)',
  'CREATE INDEX IF NOT EXISTS idx_org_status ON organizations (partnership_status)',
  'CREATE INDEX IF NOT EXISTS idx_fin_date ON financial_records (record_date)',
  'CREATE INDEX IF NOT EXISTS idx_fin_site ON financial_records (site)',
  'CREATE INDEX IF NOT EXISTS idx_fin_kind ON financial_records (kind, category)',
  'CREATE INDEX IF NOT EXISTS idx_fin_org ON financial_records (organization_id)',
  '''
CREATE TABLE IF NOT EXISTS medical_directives (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  target_role TEXT NOT NULL CHECK (target_role IN ('All', 'Doctor', 'Nurse', 'Pharmacist', 'Lab')),
  target_site TEXT NOT NULL,
  priority TEXT NOT NULL DEFAULT 'Normal' CHECK (priority IN ('Normal', 'Urgent', 'Emergency')),
  status TEXT NOT NULL DEFAULT 'Open' CHECK (status IN ('Open', 'Acknowledged', 'Completed')),
  author_id TEXT,
  status_note TEXT,
  acknowledged_by TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
)
''',
  '''
CREATE TABLE IF NOT EXISTS medical_reports (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  site TEXT NOT NULL,
  period_start TEXT,
  period_end TEXT,
  clinical_load TEXT,
  epidemic_warnings TEXT,
  drug_shortages TEXT,
  lab_turnaround TEXT,
  referral_bottlenecks TEXT,
  recommendations TEXT,
  author_id TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
)
''',
  'CREATE INDEX IF NOT EXISTS idx_directive_status ON medical_directives (status, priority)',
  'CREATE INDEX IF NOT EXISTS idx_directive_target ON medical_directives (target_role, target_site)',
  'CREATE INDEX IF NOT EXISTS idx_medreport_site ON medical_reports (site, created_at)',
];

/// Upgrades a V1 SQLite file in place. Existing rows stay.
Future<void> applySqliteV2Upgrade(DatabaseExecutor db, {DateTime? now}) async {
  final columns = await db.rawQuery('PRAGMA table_info(users)');
  final hasOrg = columns.any((row) => row['name'] == 'organization_id');
  if (!hasOrg) {
    await db.execute('ALTER TABLE users ADD COLUMN organization_id TEXT');
  }
  for (final statement in kSqliteV2Statements) {
    await db.execute(statement);
  }
  final stamp = now ?? DateTime.now().toUtc();
  final org = Organization.hopeDefault(now: stamp);
  final existingOrg = await db.query('organizations', where: 'id = ?', whereArgs: [org.id]);
  if (existingOrg.isEmpty) {
    await db.insert('organizations', org.toMap());
  }
  final settings = SystemSettings.defaults(now: stamp);
  final existingSettings = await db.query('system_settings', where: 'id = ?', whereArgs: [settings.id]);
  if (existingSettings.isEmpty) {
    await db.insert('system_settings', settings.toMap());
  }
  await _rebuildUsersForDirectorRole(db);
  await _rebuildReferralsForEscalated(db);
}

/// Replaces the retired shared training password on seeded accounts only.
///
/// A row is updated when its current salt and hash still verify as the old
/// training password and the username is one of the seeded accounts. Any
/// other password, including one an admin already set, is left as it is.
/// The new hash is also queued so a later pull cannot restore the old one.
Future<int> applySqliteV3Upgrade(DatabaseExecutor db) async {
  final rows = await db.query('users');
  var changed = 0;
  for (final row in rows) {
    final username = row['username']?.toString() ?? '';
    final salt = row['password_salt']?.toString() ?? '';
    final hash = row['password_hash']?.toString() ?? '';
    final next = replacementForRetiredAccount(username: username, salt: salt, hash: hash);
    if (next == null) continue;
    final id = row['id']?.toString() ?? '';
    if (id.isEmpty) continue;
    await db.update(
      'users',
      {'password_hash': next.hash, 'password_salt': next.salt},
      where: 'id = ?',
      whereArgs: [id],
    );
    final payload = Map<String, Object?>.from(row);
    payload['password_hash'] = next.hash;
    payload['password_salt'] = next.salt;
    await db.insert(
      'sync_queue',
      {
        'id': 'SYNC-PWD-$id',
        'table_name': 'users',
        'record_id': id,
        'operation': 'UPDATE',
        'payload': jsonEncode(payload),
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'synced_at': null,
        'status': 'pending',
        'retry_count': 0,
        'last_error': null,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    changed++;
  }
  return changed;
}

Future<void> _rebuildUsersForDirectorRole(DatabaseExecutor db) async {
  final master = await db.rawQuery("SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'users'");
  if (master.isEmpty) return;
  final sql = '${master.first['sql']}';
  if (sql.contains('MedicalDirector')) return;
  await db.execute('PRAGMA foreign_keys = OFF');
  await _swapTableKeepingRows(
    db,
    source: 'users',
    copy: 'users_v2',
    archive: 'users_v1_archive',
    createCopy: '''
CREATE TABLE users_v2 (
  id TEXT PRIMARY KEY,
  full_name TEXT,
  full_name_en TEXT,
  role TEXT CHECK (role IN ('Admin', 'Doctor', 'Nurse', 'Pharmacist', 'Lab', 'Viewer', 'MedicalDirector')),
  site TEXT,
  username TEXT UNIQUE,
  password_hash TEXT,
  password_salt TEXT,
  active INTEGER NOT NULL DEFAULT 1,
  organization_id TEXT
)
''',
    insertCopy: '''
INSERT INTO users_v2 (
  id, full_name, full_name_en, role, site, username, password_hash, password_salt, active, organization_id
)
SELECT id, full_name, full_name_en, role, site, username, password_hash, password_salt, active, organization_id
FROM users
''',
    indexes: const [
      'CREATE INDEX IF NOT EXISTS idx_users_org ON users (organization_id)',
    ],
  );
  await db.execute('PRAGMA foreign_keys = ON');
}

Future<void> _rebuildReferralsForEscalated(DatabaseExecutor db) async {
  final master = await db.rawQuery("SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'referrals'");
  if (master.isEmpty) return;
  final sql = '${master.first['sql']}';
  if (sql.contains('Escalated')) return;
  await db.execute('PRAGMA foreign_keys = OFF');
  await _swapTableKeepingRows(
    db,
    source: 'referrals',
    copy: 'referrals_v2',
    archive: 'referrals_v1_archive',
    createCopy: '''
CREATE TABLE referrals_v2 (
  id TEXT PRIMARY KEY,
  visit_id TEXT REFERENCES visits(id),
  hospital_name TEXT,
  reason TEXT,
  status TEXT CHECK (status IN ('Pending', 'Arrived', 'Completed', 'Escalated')),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
)
''',
    insertCopy: '''
INSERT INTO referrals_v2 (id, visit_id, hospital_name, reason, status, created_at, updated_at)
SELECT id, visit_id, hospital_name, reason, status, created_at, updated_at FROM referrals
''',
    indexes: const [
      'CREATE INDEX IF NOT EXISTS idx_referrals_visit ON referrals (visit_id)',
      'CREATE INDEX IF NOT EXISTS idx_referrals_status ON referrals (status)',
    ],
  );
  await db.execute('PRAGMA foreign_keys = ON');
}

/// Copies [source] into a new table and renames the original to [archive].
///
/// The original table is never dropped. If the copy count does not match,
/// the new table is removed and the original stays in place.
Future<void> _swapTableKeepingRows(
  DatabaseExecutor db, {
  required String source,
  required String copy,
  required String archive,
  required String createCopy,
  required String insertCopy,
  required List<String> indexes,
}) async {
  final before = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $source')) ?? 0;
  await db.execute(createCopy);
  await db.execute(insertCopy);
  final copied = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $copy')) ?? 0;
  if (copied != before) {
    await db.execute('DROP TABLE $copy');
    throw StateError('Refusing to replace $source: copied $copied of $before rows');
  }
  final indexesOnSource = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = ? AND name NOT LIKE 'sqlite_autoindex%'",
    [source],
  );
  for (final row in indexesOnSource) {
    final name = row['name']?.toString() ?? '';
    if (name.isEmpty) continue;
    await db.execute('DROP INDEX IF EXISTS "$name"');
  }
  final archiveExists = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
    [archive],
  );
  if (archiveExists.isEmpty) {
    await db.execute('ALTER TABLE $source RENAME TO $archive');
  } else {
    // A previous attempt already archived this table. Keep that archive and
    // retire the live name only after the copy has been verified above.
    await db.execute('ALTER TABLE $source RENAME TO ${archive}_prev');
  }
  await db.execute('ALTER TABLE $copy RENAME TO $source');
  for (final statement in indexes) {
    await db.execute(statement);
  }
}

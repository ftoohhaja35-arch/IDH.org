import 'package:flutter_test/flutter_test.dart';
import 'package:hope_caravan_app/data/memory_store.dart';
import 'package:hope_caravan_app/data/repository.dart';
import 'package:hope_caravan_app/data/sqlite_migration.dart';
import 'package:hope_caravan_app/security/password.dart';
import 'package:hope_caravan_app/security/seed_accounts.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('fresh seed uses the new hashes and rejects the retired password', () async {
    final repo = HopeRepository(MemoryStore(), now: () => DateTime.utc(2026, 11, 29, 8));
    await repo.init();
    final users = (await repo.load()).users;
    expect(users.length, kSeededPasswordHashes.length);
    for (final user in users) {
      expect(user.passwordHash, kSeededPasswordHashes[user.username], reason: user.username);
      expect(user.passwordSalt, 'hcs-${user.username}');
      expect(verifyPassword(kRetiredTrainingPassword, user.passwordSalt, user.passwordHash), isFalse);
    }
    expect(await repo.login(site: 'Tawila', role: 'Admin', password: kRetiredTrainingPassword), isNull);
  });

  test('rotation updates only accounts still on the retired password', () async {
    final store = MemoryStore();
    final repo = HopeRepository(store, now: () => DateTime.utc(2026, 11, 29, 8));
    await repo.init();
    final admin = (await repo.load()).users.singleWhere((user) => user.username == 'admin');
    await store.upsert('users', {
      ...admin.toMap(),
      'password_hash': hashPassword(kRetiredTrainingPassword, 'hcs-admin'),
      'password_salt': 'hcs-admin',
    });
    await repo.resetUserPassword(id: 'user-viewer', password: 'Custom#Viewer9');
    final viewerBefore = (await repo.load()).users.singleWhere((user) => user.username == 'viewer');

    expect(await repo.rotateRetiredSeedPasswords(), 1);

    final adminAfter = (await repo.load()).users.singleWhere((user) => user.username == 'admin');
    expect(adminAfter.passwordHash, kSeededPasswordHashes['admin']);
    expect(adminAfter.passwordSalt, 'hcs-admin');
    final viewerAfter = (await repo.load()).users.singleWhere((user) => user.username == 'viewer');
    expect(viewerAfter.passwordHash, viewerBefore.passwordHash);
    expect(viewerAfter.passwordSalt, viewerBefore.passwordSalt);
    expect(await repo.login(site: 'All', role: 'Admin', password: kRetiredTrainingPassword), isNull);
    expect(await repo.login(site: 'All', role: 'Viewer', password: 'Custom#Viewer9'), isNotNull);
    expect(replacementForRetiredAccount(username: 'someone-else', salt: 'hcs-someone-else', hash: hashPassword(kRetiredTrainingPassword, 'hcs-someone-else')), isNull);
  });

  test('sqlite v3 upgrade rewrites the retired hash and queues it', () async {
    final db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    await db.execute('''
CREATE TABLE users (
  id TEXT PRIMARY KEY,
  full_name TEXT,
  full_name_en TEXT,
  role TEXT,
  site TEXT,
  username TEXT,
  password_hash TEXT,
  password_salt TEXT,
  active INTEGER,
  organization_id TEXT
)''');
    await db.execute('''
CREATE TABLE sync_queue (
  id TEXT PRIMARY KEY,
  table_name TEXT NOT NULL,
  record_id TEXT NOT NULL,
  operation TEXT NOT NULL,
  payload TEXT,
  created_at TEXT NOT NULL,
  synced_at TEXT,
  status TEXT NOT NULL,
  retry_count INTEGER NOT NULL,
  last_error TEXT
)''');
    final custom = hashPassword('Custom#Director9', 'salt-custom');
    await db.insert('users', {
      'id': 'user-admin',
      'username': 'admin',
      'role': 'Admin',
      'site': 'All',
      'password_hash': hashPassword(kRetiredTrainingPassword, 'hcs-admin'),
      'password_salt': 'hcs-admin',
      'active': 1,
    });
    await db.insert('users', {
      'id': 'user-director',
      'username': 'director',
      'role': 'MedicalDirector',
      'site': 'All',
      'password_hash': custom,
      'password_salt': 'salt-custom',
      'active': 1,
    });

    expect(await applySqliteV3Upgrade(db), 1);
    final admin = (await db.query('users', where: 'id = ?', whereArgs: ['user-admin'])).single;
    expect(admin['password_hash'], kSeededPasswordHashes['admin']);
    expect(admin['password_salt'], 'hcs-admin');
    final director = (await db.query('users', where: 'id = ?', whereArgs: ['user-director'])).single;
    expect(director['password_hash'], custom);
    expect(director['password_salt'], 'salt-custom');
    final queue = await db.query('sync_queue');
    expect(queue, hasLength(1));
    expect(queue.single['table_name'], 'users');
    expect(queue.single['record_id'], 'user-admin');
    expect(queue.single['status'], 'pending');
    await db.close();
  });
}

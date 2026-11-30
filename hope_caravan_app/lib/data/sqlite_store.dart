import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'hope_store.dart';
import 'sql_script.dart';
import 'sqlite_migration.dart';

/// Stable file name. v1.2.1 stored this under sqflite's databases directory.
/// v1.2.2 keeps that file and also opens it from the app documents directory
/// so an update does not start a second, empty database.
const kHopeDatabaseFileName = 'hope_hcs.db';

/// On-device SQLite database for Android, iOS and desktop.
class SqliteStore implements HopeStore {
  SqliteStore({this.pathOverride});

  /// Test hook. Production leaves this null and uses [locateHopeDatabase].
  final String? pathOverride;

  Database? _db;

  Future<Database> get database async {
    final existing = _db;
    if (existing != null) return existing;
    throw StateError('SQLite store used before init()');
  }

  String? get openedPath => _db?.path;

  @override
  Future<void> init() async {
    if (_db != null) return;
    final path = pathOverride ?? await resolveHopeDatabasePath();
    _db = await openDatabase(
      path,
      version: 3,
      singleInstance: pathOverride == null,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        final script = await rootBundle.loadString('assets/sql/schema_sqlite.sql');
        for (final statement in splitSqlScript(script)) {
          final sql = statement.trim();
          if (sql.isEmpty) continue;
          if (sql.toUpperCase().startsWith('PRAGMA')) {
            await db.execute(sql);
            continue;
          }
          await db.execute(sql);
        }
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await applySqliteV2Upgrade(db);
        }
        if (oldVersion < 3) {
          await applySqliteV3Upgrade(db);
        }
      },
      // A newer file opened by an older build must keep every row.
      onDowngrade: (db, oldVersion, newVersion) async {},
    );
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null) await db.close();
  }

  @override
  Future<List<Map<String, Object?>>> all(String table) async {
    final db = await database;
    if (!kTableColumns.containsKey(table)) {
      throw StateError('Unknown table $table');
    }
    final rows = await db.query(table);
    return rows.map((row) => Map<String, Object?>.from(row)).toList();
  }

  @override
  Future<void> upsert(String table, Map<String, Object?> row) async {
    final db = await database;
    final projected = projectRow(table, row);
    await db.insert(
      table,
      projected,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> delete(String table, String id) async {
    final db = await database;
    if (!kTableColumns.containsKey(table)) {
      throw StateError('Unknown table $table');
    }
    await db.delete(table, where: 'id = ?', whereArgs: [id]);
  }
}

/// Documents-directory path, adopting the v1.2.1 databases-folder file when
/// that is the one that already holds the register.
Future<String> resolveHopeDatabasePath() async {
  final docs = await getApplicationDocumentsDirectory();
  final legacy = Directory(await getDatabasesPath());
  return locateHopeDatabase(documentsDir: docs, legacyDir: legacy);
}

/// Picks the database file and copies a legacy file forward. Never deletes
/// the legacy file, so a failed copy can be retried.
Future<String> locateHopeDatabase({
  required Directory documentsDir,
  required Directory legacyDir,
}) async {
  await documentsDir.create(recursive: true);
  final stable = File(p.join(documentsDir.path, kHopeDatabaseFileName));
  if (await stable.exists() && await stable.length() > 0) return stable.path;
  final legacy = File(p.join(legacyDir.path, kHopeDatabaseFileName));
  if (await legacy.exists() && await legacy.length() > 0) {
    await copySqliteFile(legacy, stable);
    return stable.path;
  }
  return stable.path;
}

/// Copies a SQLite file and its WAL/SHM sidecars. The source is left in place.
Future<void> copySqliteFile(File source, File target) async {
  await target.parent.create(recursive: true);
  await source.copy(target.path);
  for (final suffix in const ['-wal', '-shm']) {
    final side = File('${source.path}$suffix');
    if (await side.exists()) {
      await side.copy('${target.path}$suffix');
    }
  }
}

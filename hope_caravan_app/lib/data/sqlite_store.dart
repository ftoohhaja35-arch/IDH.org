import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'hope_store.dart';
import 'sql_script.dart';
import 'sqlite_migration.dart';

/// On-device SQLite database for Android, iOS and desktop.
class SqliteStore implements HopeStore {
  Database? _db;

  Future<Database> get database async {
    final existing = _db;
    if (existing != null) return existing;
    throw StateError('SQLite store used before init()');
  }

  @override
  Future<void> init() async {
    if (_db != null) return;
    final dir = await getDatabasesPath();
    final path = p.join(dir, 'hope_hcs.db');
    _db = await openDatabase(
      path,
      version: 3,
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
    );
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

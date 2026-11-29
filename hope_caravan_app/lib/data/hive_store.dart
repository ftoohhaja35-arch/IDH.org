import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

import 'hope_store.dart';
import 'memory_store.dart';

/// Web store. Hive persists each table in IndexedDB and keeps a memory copy.
class HiveStore implements HopeStore {
  HiveStore() : _memory = MemoryStore();

  final MemoryStore _memory;
  Box<String>? _box;

  @override
  Future<void> init() async {
    await _memory.init();
    await Hive.initFlutter();
    final box = await Hive.openBox<String>('hope_hcs_v1');
    _box = box;
    for (final table in kTableColumns.keys) {
      final raw = box.get(table);
      if (raw == null || raw.isEmpty) continue;
      final decoded = jsonDecode(raw);
      if (decoded is! List) continue;
      for (final item in decoded) {
        if (item is Map) {
          await _memory.upsert(
            table,
            item.map((key, value) => MapEntry(key.toString(), value)),
          );
        }
      }
    }
  }

  Future<void> _persist(String table) async {
    final box = _box;
    if (box == null) return;
    final rows = await _memory.all(table);
    await box.put(table, jsonEncode(rows));
  }

  @override
  Future<List<Map<String, Object?>>> all(String table) => _memory.all(table);

  @override
  Future<void> upsert(String table, Map<String, Object?> row) async {
    await _memory.upsert(table, row);
    await _persist(table);
  }

  @override
  Future<void> delete(String table, String id) async {
    await _memory.delete(table, id);
    await _persist(table);
  }
}

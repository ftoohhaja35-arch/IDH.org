import 'format.dart';
import 'hope_store.dart';

/// In-memory store used by tests and as the data held inside the web store.
class MemoryStore implements HopeStore {
  final Map<String, Map<String, Map<String, Object?>>> _tables = {
    for (final table in kTableColumns.keys) table: {},
  };
  bool ready = false;

  @override
  Future<void> init() async {
    ready = true;
  }

  void _check(String table) {
    if (!ready) {
      throw StateError('Store used before init()');
    }
    if (!_tables.containsKey(table)) {
      throw StateError('Unknown table $table');
    }
  }

  @override
  Future<List<Map<String, Object?>>> all(String table) async {
    _check(table);
    return _tables[table]!.values.map(copyRow).toList();
  }

  @override
  Future<void> upsert(String table, Map<String, Object?> row) async {
    _check(table);
    final projected = projectRow(table, row);
    final id = projected['id']?.toString() ?? '';
    if (id.isEmpty) {
      throw StateError('Row in $table is missing id');
    }
    _tables[table]![id] = projected;
  }

  @override
  Future<void> delete(String table, String id) async {
    _check(table);
    _tables[table]!.remove(id);
  }
}

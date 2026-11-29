/// Splits a SQL script into statements, keeping trigger bodies intact.
List<String> splitSqlScript(String script) {
  final statements = <String>[];
  final buffer = StringBuffer();
  var depth = 0;
  for (final rawLine in script.split('\n')) {
    final trimmed = rawLine.trim();
    if (trimmed.startsWith('--')) continue;
    if (trimmed.isEmpty && buffer.isEmpty) continue;
    buffer.writeln(rawLine);
    final upper = trimmed.toUpperCase();
    if (RegExp(r'^BEGIN\b').hasMatch(upper)) depth++;
    if (RegExp(r'^END\b').hasMatch(upper)) {
      depth = depth > 0 ? depth - 1 : 0;
    }
    if (trimmed.endsWith(';') && depth == 0) {
      var statement = buffer.toString().trim();
      if (statement.endsWith(';')) {
        statement = statement.substring(0, statement.length - 1).trim();
      }
      if (statement.isNotEmpty) statements.add(statement);
      buffer.clear();
    }
  }
  final tail = buffer.toString().trim();
  if (tail.isNotEmpty) statements.add(tail.endsWith(';') ? tail.substring(0, tail.length - 1).trim() : tail);
  return statements;
}

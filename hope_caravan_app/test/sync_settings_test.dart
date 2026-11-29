import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hope_caravan_app/data/memory_store.dart';
import 'package:hope_caravan_app/data/repository.dart';
import 'package:hope_caravan_app/screens/sync_settings_dialog.dart';
import 'package:hope_caravan_app/services/supabase_settings.dart';
import 'package:hope_caravan_app/services/sync_service.dart';
import 'package:hope_caravan_app/state/app_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('sync settings shows the queue and a live read', (tester) async {
    final repo = HopeRepository(
      MemoryStore(),
      now: () => DateTime(2026, 11, 29, 9),
    );
    await repo.init();
    await repo.store.upsert('sync_queue', {
      'id': 'SYNC-widget',
      'table_name': 'patients',
      'record_id': 'P-WIDGET',
      'operation': 'UPDATE',
      'payload': jsonEncode({'id': 'P-WIDGET', 'full_name': 'Widget'}),
      'created_at': '2026-11-29T00:00:00Z',
      'synced_at': null,
      'status': 'pending',
      'retry_count': 0,
      'last_error': null,
    });
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/auth/v1/health')) {
        return http.Response('{"version":"v2"}', 200);
      }
      if (request.method == 'GET') return http.Response('[]', 200);
      expect(request.method, 'POST');
      expect(
        request.headers['Prefer'],
        contains('resolution=merge-duplicates'),
      );
      final body = jsonDecode(request.body) as Map<String, Object?>;
      expect(body['id'], 'P-WIDGET');
      expect(body.containsKey('quantity_available'), isFalse);
      return http.Response('', 201);
    });
    final app = AppController(
      repo: repo,
      syncService: SyncService(
        client: client,
        settings: MemorySupabaseSettingsStore(),
      ),
    );
    final admin = (await repo.load()).users.singleWhere(
          (user) => user.role == 'Admin',
        );
    app
      ..user = admin
      ..arabic = false
      ..ready = true
      ..snapshot = await repo.load();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppController>.value(
        value: app,
        child: const MaterialApp(home: SyncSettingsDialog()),
      ),
    );

    expect(find.byKey(const Key('supabase-url')), findsOneWidget);
    expect(find.text(kDefaultSupabaseUrl), findsWidgets);
    expect(find.text('1 change(s) waiting'), findsOneWidget);
    expect(find.text('Project URL'), findsOneWidget);
    expect(find.byKey(const Key('sync-now')), findsOneWidget);

    await tester.tap(find.byKey(const Key('test-connection')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Connected. A live read succeeded.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('sync-now')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Synced 1 up and 0 down.'), findsOneWidget);
    expect(find.text('0 change(s) waiting'), findsOneWidget);
    expect(app.lastSyncAt, isNotNull);
  });
}

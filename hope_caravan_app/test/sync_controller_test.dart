import 'package:flutter_test/flutter_test.dart';
import 'package:hope_caravan_app/data/memory_store.dart';
import 'package:hope_caravan_app/data/repository.dart';
import 'package:hope_caravan_app/services/session_store.dart';
import 'package:hope_caravan_app/services/supabase_settings.dart';
import 'package:hope_caravan_app/services/sync_service.dart';
import 'package:hope_caravan_app/state/app_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'login and a saved write sync in the background, a bad password does not',
    () async {
      final repo = HopeRepository(
        MemoryStore(),
        now: () => DateTime(2026, 11, 29, 9),
      );
      await repo.init();
      await repo.resetUserPassword(id: 'user-admin', password: 'Test#Admin1');
      final sync = _RecordingSync();
      final app = AppController(
        repo: repo,
        syncService: sync,
        sessionStore: _MemorySession(),
      );

      expect(
        await app.login(site: 'Tawila', role: 'Admin', password: 'nope'),
        isFalse,
      );
      await app.syncIdle;
      expect(sync.calls, 0);

      expect(
        await app.login(site: 'Tawila', role: 'Admin', password: 'Test#Admin1'),
        isTrue,
      );
      await app.syncIdle;
      expect(sync.calls, 1);
      expect(app.syncState, 'offline');

      final created = await app.register({
        'nameAr': 'طفلة',
        'nameEn': 'Child',
        'gender': 'Female',
        'site': 'Tawila',
        'age': 3,
      });
      expect(created, isNotNull);
      await app.syncIdle;
      expect(sync.calls, 2);
      expect(app.bannerEn, contains(created!.id));

      final manual = await app.syncNow();
      expect(manual.offline, isTrue);
      expect(sync.calls, 3);
      expect(app.bannerEn, contains('No connection'));
      expect(app.busy, isFalse);
    },
  );
}

class _RecordingSync extends SyncService {
  _RecordingSync()
      : super(
          url: 'https://example.supabase.co',
          anonKey: 'publishable',
          client: MockClient((_) async => http.Response('[]', 200)),
          settings: MemorySupabaseSettingsStore(),
        );

  int calls = 0;

  @override
  Future<SyncReport> synchronize(HopeRepository repo) async {
    calls++;
    return const SyncReport(
      configured: true,
      pushed: 0,
      failed: 0,
      pulled: 0,
      skipped: 0,
      offline: true,
      reachedServer: false,
      messageEn: 'No connection. 1 change(s) stay on this device.',
      messageAr: 'لا يوجد اتصال.',
    );
  }
}

class _MemorySession extends SessionStore {
  @override
  Future<SessionData?> read() async => null;

  @override
  Future<void> write(SessionData session) async {}

  @override
  Future<void> clear() async {}

  @override
  Future<bool> readArabic() async => false;

  @override
  Future<void> writeArabic(bool arabic) async {}
}

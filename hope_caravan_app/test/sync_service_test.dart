import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hope_caravan_app/data/memory_store.dart';
import 'package:hope_caravan_app/data/repository.dart';
import 'package:hope_caravan_app/data/sync_codec.dart';
import 'package:hope_caravan_app/models/records.dart';
import 'package:hope_caravan_app/services/supabase_settings.dart';
import 'package:hope_caravan_app/services/sync_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('defaults to the HOPE project and still accepts an override', () async {
    final memory = MemorySupabaseSettingsStore();
    final service = SyncService(
      client: MockClient((_) async => http.Response('[]', 200)),
      settings: memory,
    );
    expect(service.configured, isTrue);
    expect(service.url, kDefaultSupabaseUrl);
    expect(service.anonKey, kDefaultSupabaseAnonKey);
    expect(service.usingOverride, isFalse);

    final custom = SyncService(
      url: 'https://override.supabase.co',
      anonKey: 'publishable-override',
      client: MockClient((_) async => http.Response('[]', 200)),
      settings: MemorySupabaseSettingsStore(),
    );
    expect(custom.url, 'https://override.supabase.co');
    await custom.restoreSettings();
    expect(custom.url, 'https://override.supabase.co');

    await service.saveSettings(
      url: 'https://other.supabase.co',
      anonKey: 'sb_publishable_other',
    );
    final restored = SyncService(
      client: MockClient((_) async => http.Response('[]', 200)),
      settings: memory,
    );
    await restored.restoreSettings();
    expect(restored.url, 'https://other.supabase.co');
    expect(restored.anonKey, 'sb_publishable_other');
    expect(restored.usingOverride, isTrue);
    await restored.resetSettings();
    expect(restored.url, kDefaultSupabaseUrl);
    expect(restored.usingOverride, isFalse);

    expect(
      service.validateSettings('http://example.supabase.co', 'key'),
      'url',
    );
    expect(service.validateSettings('https://example.supabase.co', ''), 'key');
    expect(
      service.validateSettings('https://example.supabase.co', 'sb_secret_live'),
      'secret',
    );
    expect(
      service.validateSettings(
        'https://example.supabase.co',
        'service_role-key',
      ),
      'secret',
    );
    expect(
      service.validateSettings(
        'https://example.supabase.co',
        'sb_publishable_ok',
      ),
      isNull,
    );

    final off = SyncService(
      url: '',
      anonKey: '',
      client: MockClient(
        (request) async => fail('unconfigured sync must not call the network'),
      ),
      settings: MemorySupabaseSettingsStore(),
    );
    final repo = HopeRepository(
      MemoryStore(),
      now: () => DateTime.utc(2026, 11, 29),
    );
    await repo.init();
    final report = await off.synchronize(repo);
    expect(report.configured, isFalse);
    expect(report.offline, isFalse);
  });

  test('push sends dependency order, sanitized bodies, and delete', () async {
    final repo = await _repo();
    await _enqueue(
      repo,
      table: 'pharmacy_dispensing',
      id: 'D1',
      created: '2000-01-01T00:00:00Z',
    );
    await _enqueue(
      repo,
      table: 'pharmacy_stock',
      id: 'S1',
      created: '2022-01-01T00:00:00Z',
      payload: {
        'id': 'S1',
        'drug_name': 'ORS',
        'quantity_in': 8,
        'quantity_out': 3,
        'quantity_available': 5,
        'min_level': 1,
      },
    );
    await _enqueue(
      repo,
      table: 'lab_results',
      id: 'L1',
      created: '2021-01-01T00:00:00Z',
      payload: {
        'id': 'L1',
        'notified': 0,
        'acknowledged': 1,
        'result': 'Positive',
      },
    );
    await _enqueue(
      repo,
      table: 'users',
      id: 'U1',
      created: '2024-01-01T00:00:00Z',
      payload: {'id': 'U1', 'active': 1, 'role': 'Nurse'},
    );
    await _enqueue(
      repo,
      table: 'patients',
      id: 'P1',
      created: '2023-01-01T00:00:00Z',
    );
    await _enqueue(
      repo,
      table: 'visits',
      id: 'V1',
      created: '2019-01-01T00:00:00Z',
    );
    await _enqueue(
      repo,
      table: 'nutrition',
      id: 'N1',
      created: '2022-06-01T00:00:00Z',
      payload: {
        'id': 'N1',
        'oedema': 1,
        'referred_to_otp': 0,
        'referred_to_sfp': 0,
        'needs_inpatient': 0,
      },
    );
    await _enqueue(
      repo,
      table: 'referrals',
      id: 'R1',
      created: '2018-01-01T00:00:00Z',
      operation: 'DELETE',
    );

    final requests = <http.Request>[];
    final service = _service((request) async {
      requests.add(request);
      return http.Response('', request.method == 'DELETE' ? 204 : 201);
    });

    final report = await service.push(repo);
    expect(report.failed, 0);
    expect(report.pushed, 8);
    expect(requests.map((request) => request.url.path.split('/').last), [
      'users',
      'patients',
      'visits',
      'referrals',
      'lab_results',
      'pharmacy_stock',
      'nutrition',
      'pharmacy_dispensing',
    ]);

    final user = requests.first;
    expect(user.method, 'POST');
    expect(user.headers['apikey'], kDefaultSupabaseAnonKey);
    expect(user.headers['Authorization'], 'Bearer $kDefaultSupabaseAnonKey');
    expect(
      user.headers['Prefer'],
      'resolution=merge-duplicates,return=minimal',
    );
    expect(user.url.queryParameters['on_conflict'], 'id');
    expect(jsonDecode(user.body), {
      'id': 'U1',
      'active': true,
      'role': 'Nurse',
    });

    final referral = requests[3];
    expect(referral.method, 'DELETE');
    expect(referral.url.queryParameters['id'], 'eq.R1');

    final lab = jsonDecode(requests[4].body) as Map<String, Object?>;
    expect(lab['notified'], isFalse);
    expect(lab['acknowledged'], isTrue);

    final stock = jsonDecode(requests[5].body) as Map<String, Object?>;
    expect(stock.containsKey('quantity_available'), isFalse);
    expect(stock['quantity_out'], 3);

    final nutrition = jsonDecode(requests[6].body) as Map<String, Object?>;
    expect(nutrition['oedema'], isTrue);
    expect(nutrition['referred_to_otp'], isFalse);

    final queued = await repo.store.all('sync_queue');
    expect(queued.every((row) => row['status'] == 'synced'), isTrue);
    expect(queued.every((row) => row['synced_at'] != null), isTrue);
  });

  test('an HTTP failure is recorded and retried, then marked synced', () async {
    final repo = await _repo();
    await _enqueue(
      repo,
      table: 'patients',
      id: 'P-ERR',
      created: '2026-01-01T00:00:00Z',
    );
    var calls = 0;
    final service = _service((request) async {
      calls++;
      if (calls == 1) {
        return http.Response(
          '{"code":"42501","message":"row-level security"}',
          401,
        );
      }
      return http.Response('', 201);
    });

    final first = await service.push(repo);
    expect(first.failed, 1);
    expect(first.pushed, 0);
    expect(first.messageEn, contains('Row level security'));
    final errored = (await repo.store.all('sync_queue')).single;
    expect(errored['status'], 'error');
    expect(errored['retry_count'], 1);
    expect(errored['last_error'], contains('42501'));

    final second = await service.push(repo);
    expect(second.failed, 0);
    expect(second.pushed, 1);
    final synced = (await repo.store.all('sync_queue')).single;
    expect(synced['status'], 'synced');
    expect(synced['synced_at'], isNotNull);
  });

  test(
    'a dropped connection leaves the row pending and does not crash',
    () async {
      final repo = await _repo();
      await _enqueue(
        repo,
        table: 'patients',
        id: 'P-OFF',
        created: '2026-01-01T00:00:00Z',
      );
      final service = _service((request) async {
        if (request.url.path.endsWith('/health')) {
          throw http.ClientException('offline');
        }
        return fail('push must not start when the health check cannot connect');
      });

      final report = await service.synchronize(repo);
      expect(report.offline, isTrue);
      expect(report.pushed, 0);
      final row = (await repo.store.all('sync_queue')).single;
      expect(row['status'], 'pending');
      expect(row['retry_count'], 0);

      final direct = _service(
        (_) async => throw http.ClientException('socket down'),
      );
      final pushed = await direct.push(repo);
      expect(pushed.offline, isTrue);
      expect(pushed.messageEn, contains('connection dropped'));
      final still = (await repo.store.all('sync_queue')).single;
      expect(still['status'], 'pending');
      expect(still['retry_count'], 0);
    },
  );

  test(
    'pull applies newer rows, keeps local winners, and fixes stock',
    () async {
      final repo = await _repo();
      await repo.store.upsert(
        'patients',
        _patient('P-OLD', 'Local Newer', '2026-06-02T00:00:00.000Z'),
      );
      await repo.store.upsert(
        'patients',
        _patient('P-TAKE', 'Local Older', '2026-06-01T00:00:00.000Z'),
      );
      await repo.store.upsert(
        'patients',
        _patient('P-TIE', 'Local Tie', '2026-06-01T00:00:00.000Z'),
      );
      await repo.store.upsert(
        'patients',
        _patient('P-PEND', 'Pending Local', '2026-01-01T00:00:00.000Z'),
      );
      await _enqueue(
        repo,
        table: 'patients',
        id: 'P-PEND',
        created: '2026-02-01T00:00:00Z',
        payload: {'id': 'P-PEND', 'full_name': 'Pending Local'},
      );

      final service = _service((request) async {
        if (request.method != 'GET') return http.Response('', 201);
        final table = request.url.path.split('/').last;
        final body = switch (table) {
          'patients' => [
              _patient('P-OLD', 'Remote Older', '2026-06-01T00:00:00.000Z'),
              _patient('P-TAKE', 'Remote Newer', '2026-06-03T00:00:00.000Z'),
              _patient('P-TIE', 'Remote Tie', '2026-06-01T00:00:00.000Z'),
              _patient(
                'P-PEND',
                'Remote Should Lose',
                '2026-12-01T00:00:00.000Z',
              ),
              _patient('P-NEW', 'Inserted', '2026-07-01T00:00:00.000Z'),
            ],
          'pharmacy_stock' => [
              {
                'id': 'STK-PULL',
                'drug_name': 'Zinc',
                'quantity_in': 10,
                'quantity_out': 4,
                'quantity_available': 999,
                'min_level': 2,
                'updated_at': '2026-07-01T00:00:00.000Z',
              },
            ],
          'users' => [
              {
                'id': 'user-pull',
                'full_name': 'Pull',
                'role': 'Viewer',
                'site': 'Tawila',
                'active': true,
              },
            ],
          'lab_results' => [
              {
                'id': 'LAB-PULL',
                'visit_id': 'VIS-X',
                'notified': false,
                'acknowledged': true,
                'result': 'Negative',
              },
            ],
          'nutrition' => [
              {
                'id': 'NUT-PULL',
                'visit_id': 'VIS-X',
                'oedema': true,
                'referred_to_otp': false,
                'referred_to_sfp': true,
                'needs_inpatient': false,
              },
            ],
          _ => const <Map<String, Object?>>[],
        };
        return http.Response(jsonEncode(body), 200);
      });

      final report = await service.pull(repo);
      expect(report.failed, 0);
      expect(report.pulled, 7);
      expect(report.skipped, 2);

      expect(
        (await repo.findRow('patients', 'P-OLD'))!['full_name'],
        'Local Newer',
      );
      expect(
        (await repo.findRow('patients', 'P-TAKE'))!['full_name'],
        'Remote Newer',
      );
      expect(
        (await repo.findRow('patients', 'P-TIE'))!['full_name'],
        'Remote Tie',
      );
      expect(
        (await repo.findRow('patients', 'P-PEND'))!['full_name'],
        'Pending Local',
      );
      expect(
        (await repo.findRow('patients', 'P-NEW'))!['full_name'],
        'Inserted',
      );

      final stock = (await repo.findRow('pharmacy_stock', 'STK-PULL'))!;
      expect(stock['quantity_available'], 6);
      expect(StockItem.fromMap(stock).available, 6);

      final user = (await repo.findRow('users', 'user-pull'))!;
      expect(user['active'], 1);
      expect(AppUser.fromMap(user).active, isTrue);

      final lab = (await repo.findRow('lab_results', 'LAB-PULL'))!;
      expect(lab['notified'], 0);
      expect(lab['acknowledged'], 1);
      expect(LabResult.fromMap(lab).notified, isFalse);
      expect(LabResult.fromMap(lab).acknowledged, isTrue);

      final nutrition = (await repo.findRow('nutrition', 'NUT-PULL'))!;
      expect(nutrition['oedema'], 1);
      expect(nutrition['referred_to_sfp'], 1);
      expect(NutritionRec.fromMap(nutrition).oedema, isTrue);

      final snap = await repo.load();
      expect(snap.patients.any((row) => row.id == 'P-NEW'), isTrue);
      expect(snap.pendingSync, 1);
    },
  );

  test('missing v1.2 tables do not fail the original eight', () async {
    final repo = await _repo();
    await _enqueue(
      repo,
      table: 'organizations',
      id: 'org-hope',
      created: '2026-01-01T00:00:00Z',
      payload: {'id': 'org-hope', 'name_en': 'HOPE'},
    );
    await _enqueue(
      repo,
      table: 'patients',
      id: 'P-NEW',
      created: '2026-01-02T00:00:00Z',
      payload: {'id': 'P-NEW', 'full_name': 'New patient'},
    );
    final service = _service((request) async {
      if (request.url.path.endsWith('/health')) {
        return http.Response('{}', 200);
      }
      final table = request.url.path.split('/').last;
      if (kOptionalSyncTables.contains(table)) {
        return http.Response(
          '{"code":"PGRST205","message":"Could not find the table public.$table in the schema cache"}',
          404,
        );
      }
      if (request.method == 'GET') {
        if (table == 'patients') {
          return http.Response(
            jsonEncode([_patient('P-REMOTE', 'Remote', '2026-08-01T00:00:00.000Z')]),
            200,
          );
        }
        return http.Response('[]', 200);
      }
      return http.Response('', 201);
    });

    final report = await service.synchronize(repo);
    expect(report.failed, 0);
    expect(report.offline, isFalse);
    expect(report.pushed, 1);
    expect(report.pulled, 1);
    final queued = await repo.store.all('sync_queue');
    final org = queued.singleWhere((row) => row['table_name'] == 'organizations');
    expect(org['status'], 'pending');
    final ids = (await repo.store.all('patients')).map((row) => row['id']).toList();
    expect(ids, contains('P-REMOTE'));
    expect((await repo.findRow('patients', 'P-REMOTE'))!['full_name'], 'Remote');
    final patientQueue = queued.singleWhere((row) => row['record_id'] == 'P-NEW');
    expect(patientQueue['status'], 'synced');
  });
}

Future<HopeRepository> _repo() async {
  final repo = HopeRepository(
    MemoryStore(),
    now: () => DateTime.utc(2026, 11, 29, 9),
  );
  await repo.init();
  return repo;
}

SyncService _service(
  Future<http.Response> Function(http.Request request) handle,
) {
  return SyncService(
    client: MockClient(handle),
    settings: MemorySupabaseSettingsStore(),
  );
}

Future<void> _enqueue(
  HopeRepository repo, {
  required String table,
  required String id,
  required String created,
  String operation = 'UPDATE',
  Map<String, Object?>? payload,
}) {
  return repo.store.upsert('sync_queue', {
    'id': 'SYNC-$table-$id',
    'table_name': table,
    'record_id': id,
    'operation': operation,
    'payload': jsonEncode(payload ?? {'id': id}),
    'created_at': created,
    'synced_at': null,
    'status': 'pending',
    'retry_count': 0,
    'last_error': null,
  });
}

Map<String, Object?> _patient(String id, String name, String updated) {
  return {
    'id': id,
    'qr_code': 'HCS|$id',
    'full_name': name,
    'full_name_en': name,
    'age': 4,
    'gender': 'Female',
    'location': 'Tawila',
    'created_at': '2026-06-01T00:00:00.000Z',
    'updated_at': updated,
  };
}

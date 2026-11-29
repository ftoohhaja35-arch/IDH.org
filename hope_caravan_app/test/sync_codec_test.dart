import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hope_caravan_app/data/sync_codec.dart';

void main() {
  test('push payload drops quantity_available and emits JSON booleans', () {
    final stock = payloadForPush('pharmacy_stock', {
      'id': 'STK-1',
      'drug_name': 'Amoxicillin',
      'quantity_in': 5,
      'quantity_out': 2,
      'quantity_available': 3,
      'min_level': 1,
    });
    expect(stock.containsKey('quantity_available'), isFalse);
    expect(jsonEncode(stock).contains('quantity_available'), isFalse);
    expect(stock['quantity_in'], 5);

    final lab = payloadForPush('lab_results', {
      'id': 'LAB-1',
      'notified': 0,
      'acknowledged': 1,
      'result': 'Positive',
    });
    final labJson = jsonEncode(lab);
    expect(labJson, contains('"notified":false'));
    expect(labJson, contains('"acknowledged":true'));

    final nutrition = payloadForPush('nutrition', {
      'id': 'NUT-1',
      'oedema': 1,
      'referred_to_otp': 0,
      'referred_to_sfp': '1',
      'needs_inpatient': false,
    });
    expect(nutrition['oedema'], isTrue);
    expect(nutrition['referred_to_otp'], isFalse);
    expect(nutrition['referred_to_sfp'], isTrue);
    expect(nutrition['needs_inpatient'], isFalse);

    final user = payloadForPush('users', {
      'id': 'user-1',
      'active': 1,
      'role': 'Nurse',
    });
    expect(jsonEncode(user), contains('"active":true'));
    expect(user['role'], 'Nurse');
  });

  test('pull payload stores 0/1 flags and recomputes quantity_available', () {
    final lab = rowForLocal('lab_results', {
      'id': 'LAB-1',
      'notified': true,
      'acknowledged': false,
      'extra': 'drop me',
    });
    expect(lab['notified'], 1);
    expect(lab['acknowledged'], 0);
    expect(lab.containsKey('extra'), isFalse);

    final decoded = jsonDecode(
      jsonEncode(
        payloadForPush('lab_results', {
          'id': 'LAB-2',
          'notified': 0,
          'acknowledged': 1,
        }),
      ),
    ) as Map;
    final roundTrip = rowForLocal(
      'lab_results',
      decoded.map((key, value) => MapEntry(key.toString(), value)),
    );
    expect(roundTrip['notified'], 0);
    expect(roundTrip['acknowledged'], 1);

    final stock = rowForLocal('pharmacy_stock', {
      'id': 'STK-1',
      'drug_name': 'ORS',
      'quantity_in': 10,
      'quantity_out': 4,
      'quantity_available': 999,
      'min_level': 2,
    });
    expect(stock['quantity_available'], 6);
    expect(stock['quantity_in'], 10);

    final user = rowForLocal('users', {
      'id': 'user-1',
      'active': true,
      'role': 'Admin',
    });
    expect(user['active'], 1);
    final nutrition = rowForLocal('nutrition', {
      'id': 'NUT-1',
      'oedema': false,
      'referred_to_otp': true,
      'referred_to_sfp': false,
      'needs_inpatient': true,
    });
    expect(nutrition['oedema'], 0);
    expect(nutrition['referred_to_otp'], 1);
    expect(nutrition['needs_inpatient'], 1);
  });

  test('queue order follows table dependencies, then created_at', () {
    final ordered = orderSyncQueue([
      _queue('pharmacy_dispensing', '2000-01-01T00:00:00Z'),
      _queue('lab_results', '2021-01-01T00:00:00Z'),
      _queue('pharmacy_stock', '2022-01-01T00:00:00Z'),
      _queue('users', '2024-01-01T00:00:00Z'),
      _queue('patients', '2023-01-01T00:00:00Z'),
      _queue('visits', '2019-01-01T00:00:00Z'),
      _queue('nutrition', '2022-01-01T00:00:00Z'),
      _queue('referrals', '2018-01-01T00:00:00Z'),
    ]);
    expect(ordered.map((row) => row['table_name']), [
      'users',
      'patients',
      'visits',
      'referrals',
      'lab_results',
      'nutrition',
      'pharmacy_stock',
      'pharmacy_dispensing',
    ]);
  });

  test('only pending rows and errors under the retry cap are drained', () {
    expect(isRetryableQueueRow('pending', 0), isTrue);
    expect(isRetryableQueueRow('error', 7), isTrue);
    expect(isRetryableQueueRow('error', 8), isFalse);
    expect(isRetryableQueueRow('synced', 0), isFalse);
    expect(queueBlocksPull('error'), isTrue);
    expect(queueBlocksPull('synced'), isFalse);
  });

  test('last-write-wins keeps a newer local row and an unsynced edit', () {
    expect(
      decideRemoteApply(
        tracksUpdatedAt: true,
        localExists: true,
        pendingLocal: false,
        localUpdatedAt: DateTime.utc(2026, 6, 2),
        remoteUpdatedAt: DateTime.utc(2026, 6, 1),
      ),
      RemoteApply.keepLocal,
    );
    expect(
      decideRemoteApply(
        tracksUpdatedAt: true,
        localExists: true,
        pendingLocal: false,
        localUpdatedAt: DateTime.utc(2026, 6, 1),
        remoteUpdatedAt: DateTime.utc(2026, 6, 3),
      ),
      RemoteApply.apply,
    );
    expect(
      decideRemoteApply(
        tracksUpdatedAt: true,
        localExists: true,
        pendingLocal: false,
        localUpdatedAt: DateTime.utc(2026, 6, 1),
        remoteUpdatedAt: DateTime.utc(2026, 6, 1),
      ),
      RemoteApply.apply,
    );
    expect(
      decideRemoteApply(
        tracksUpdatedAt: true,
        localExists: true,
        pendingLocal: true,
        localUpdatedAt: DateTime.utc(2026, 1, 1),
        remoteUpdatedAt: DateTime.utc(2026, 12, 1),
      ),
      RemoteApply.keepLocal,
    );
    expect(
      decideRemoteApply(
        tracksUpdatedAt: true,
        localExists: false,
        pendingLocal: false,
        remoteUpdatedAt: DateTime.utc(2026, 6, 1),
      ),
      RemoteApply.apply,
    );
    expect(
      decideRemoteApply(
        tracksUpdatedAt: false,
        localExists: true,
        pendingLocal: false,
      ),
      RemoteApply.apply,
    );
    expect(
      decideRemoteApply(
        tracksUpdatedAt: true,
        localExists: true,
        pendingLocal: false,
        localUpdatedAt: DateTime.utc(2026, 6, 1),
      ),
      RemoteApply.keepLocal,
    );
  });
}

Map<String, Object?> _queue(String table, String created) {
  return {
    'id': 'SYNC-$table',
    'table_name': table,
    'record_id': table,
    'created_at': created,
  };
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hope_caravan_app/app.dart';
import 'package:hope_caravan_app/clinical/catalog.dart';
import 'package:hope_caravan_app/data/memory_store.dart';
import 'package:hope_caravan_app/data/repository.dart';
import 'package:hope_caravan_app/data/seed_data.dart';
import 'package:hope_caravan_app/data/sqlite_store.dart';
import 'package:hope_caravan_app/models/settings.dart';
import 'package:hope_caravan_app/screens/login_screen.dart';
import 'package:hope_caravan_app/screens/shell.dart';
import 'package:hope_caravan_app/services/session_store.dart';
import 'package:hope_caravan_app/services/supabase_settings.dart';
import 'package:hope_caravan_app/services/sync_service.dart';
import 'package:hope_caravan_app/state/app_controller.dart';
import 'package:hope_caravan_app/theme/hope_theme.dart';
import 'package:hope_caravan_app/widgets/hope_chrome.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('more shell is open to every role', () {
    const roles = ['Admin', 'MedicalDirector', 'Doctor', 'Nurse', 'Pharmacist', 'Lab', 'Viewer'];
    for (final role in roles) {
      expect(shellAllows(role, 'more'), isTrue, reason: role);
      expect(shellAllows(role, 'patients'), isTrue, reason: role);
      expect(shellAllows(role, 'inventory'), isTrue, reason: role);
      expect(roleCanManagePatients(role), role == 'Admin' || role == 'MedicalDirector' || role == 'Doctor' || role == 'Nurse', reason: role);
    }
    expect(roleCanManagePatients('Pharmacist'), isFalse);
    expect(roleCanManagePatients('Lab'), isFalse);
    expect(roleCanManagePatients('Viewer'), isFalse);
  });

  testWidgets('more tab and logout work for every role', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const accounts = <(String, String, String)>[
      ('Admin', 'All', 'user-admin'),
      ('MedicalDirector', 'All', 'user-director'),
      ('Doctor', 'Tawila', 'user-doctor-twl'),
      ('Nurse', 'Tawila', 'user-nurse-twl'),
      ('Pharmacist', 'Tawila', 'user-pharmacist-twl'),
      ('Lab', 'Tawila', 'user-lab-twl'),
      ('Viewer', 'All', 'user-viewer'),
    ];
    for (final account in accounts) {
      final app = await _signedIn(role: account.$1, site: account.$2, userId: account.$3);
      final before = (await app.repo.load()).patients.length;
      await tester.pumpWidget(HopeApp(controller: app));
      await tester.pump();
      app.selectShellTab(3);
      await tester.pumpAndSettle();

      expect(find.textContaining('لا يفتح هذه الشاشة'), findsNothing, reason: account.$1);
      expect(find.byKey(const Key('more-profile')), findsOneWidget, reason: account.$1);
      expect(find.byKey(const Key('more-logout')), findsOneWidget, reason: account.$1);
      expect(find.byKey(const Key('more-language')), findsOneWidget, reason: account.$1);
      expect(find.byKey(const Key('more-sync-now')), findsOneWidget, reason: account.$1);
      expect(find.byKey(const Key('more-profile-name')), findsOneWidget, reason: account.$1);
      if (app.can('settings')) {
        expect(find.byKey(const Key('more-item-settings')), findsOneWidget, reason: account.$1);
      } else {
        expect(find.byKey(const Key('more-item-settings')), findsNothing, reason: account.$1);
      }
      if (app.can('reports')) {
        expect(find.byKey(const Key('more-item-reports')), findsOneWidget, reason: account.$1);
      }

      await tester.tap(find.byKey(const Key('more-logout')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-logout')));
      await tester.pumpAndSettle();
      expect(app.user, isNull, reason: account.$1);
      expect(find.byType(LoginScreen), findsOneWidget, reason: account.$1);
      expect((await app.repo.load()).patients.length, before, reason: account.$1);
    }
  });

  testWidgets('dashboard logout and site chips show their names', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final app = await _signedIn(role: 'Admin', site: 'All', userId: 'user-admin');
    app.arabic = true;
    await tester.pumpWidget(HopeApp(controller: app));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard-logout')), findsOneWidget);
    final chip = find.byKey(const Key('site-chip-Tawila'));
    expect(chip, findsOneWidget);
    final label = tester.widget<Text>(find.descendant(of: chip, matching: find.byType(Text)));
    expect(label.data, 'طويلة');
    expect(label.style?.color, HopeColors.ink);
    expect(find.text('الفاشر'), findsWidgets);
    expect(find.text('الجنينة'), findsWidgets);
    expect(find.text('زالنجي'), findsWidgets);
    expect(find.text('نيالا'), findsWidgets);
    final list = tester.widget<ListView>(find.byType(ListView).first);
    expect(list.padding, kHopeScreenPadding);

    app.arabic = false;
    app.chrome.value++;
    await tester.pumpAndSettle();
    final english = tester.widget<Text>(find.descendant(of: find.byKey(const Key('site-chip-El Fasher')), matching: find.byType(Text)));
    expect(english.data, 'Fasher');
    expect(english.style?.color, HopeColors.ink);

    await tester.tap(find.byKey(const Key('dashboard-logout')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-logout')));
    await tester.pumpAndSettle();
    expect(app.user, isNull);
    expect((await app.repo.load()).patients, isNotEmpty);
  });

  testWidgets('patient register and clinic queue expose edit and delete', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final app = await _signedIn(role: 'Nurse', site: 'Tawila', userId: 'user-nurse-twl');
    final patient = app.scopedPatients.first;
    await tester.pumpWidget(HopeApp(controller: app));
    await tester.pump();
    app.selectShellTab(1);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('patients-register')), findsOneWidget);
    expect(find.byKey(const Key('patients-clinic')), findsOneWidget);
    expect(find.byKey(const Key('new-patient')), findsOneWidget);
    expect(find.text('سجل المرضى'), findsOneWidget);
    expect(find.text('طابور العيادة'), findsOneWidget);

    await tester.tap(find.byKey(Key('patient-edit-${patient.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('patient-name-ar')), 'اسم معدّل');
    await tester.enterText(find.byKey(const Key('patient-notes')), 'ملاحظة العيادة');
    await tester.tap(find.byKey(const Key('patient-save')));
    await tester.pumpAndSettle();

    final edited = (await app.repo.load()).patients.singleWhere((row) => row.id == patient.id);
    expect(edited.fullName, 'اسم معدّل');
    final visit = (await app.repo.load()).visits.where((row) => row.patientId == patient.id).toList()
      ..sort((a, b) => (b.updatedAt ?? DateTime(2000)).compareTo(a.updatedAt ?? DateTime(2000)));
    expect(visit.first.notes, contains('ملاحظة العيادة'));
    expect(
      (await app.repo.pendingSync()).any((row) => row['table_name'] == 'patients' && row['record_id'] == patient.id && row['operation'] == 'UPDATE'),
      isTrue,
    );

    await tester.tap(find.byKey(Key('patient-delete-${patient.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-patient')));
    await tester.pumpAndSettle();
    final after = await app.repo.load();
    expect(after.patients.any((row) => row.id == patient.id), isFalse);
    expect(after.visits.any((row) => row.patientId == patient.id), isFalse);
    final queued = await app.repo.pendingSync();
    final patientDelete = queued.indexWhere((row) => row['table_name'] == 'patients' && row['record_id'] == patient.id && row['operation'] == 'DELETE');
    expect(patientDelete, isNonNegative);
    final visitDeletes = queued.where((row) => row['table_name'] == 'visits' && row['operation'] == 'DELETE' && visit.any((item) => item.id == row['record_id']));
    for (final row in visitDeletes) {
      expect(queued.indexOf(row), lessThan(patientDelete));
    }

    await tester.tap(find.byKey(const Key('patients-clinic')));
    await tester.pumpAndSettle();
    expect(find.text('الترتيب حسب الخطورة'), findsOneWidget);
  });

  test('deleting a patient removes dependent rows and queues the delete', () async {
    final repo = HopeRepository(MemoryStore(), now: () => DateTime.utc(2026, 11, 29, 9));
    await repo.init();
    final created = await repo.registerPatient(
      fullName: 'طفل للحذف',
      fullNameEn: 'Child To Delete',
      gender: 'Male',
      site: 'Tawila',
      age: 4,
      phone: '091000',
      notes: 'fever',
    );
    await repo.saveLabResult(visitId: created.visit.id, testType: 'Malaria', result: 'Positive', unit: 'RDT', labTech: 'user-lab-twl');
    await repo.addReferral(visitId: created.visit.id, hospital: 'Tawila Rural Hospital', reason: 'Review');
    await repo.deletePatient(created.patient.id);
    final snap = await repo.load();
    expect(snap.patients.any((row) => row.id == created.patient.id), isFalse);
    expect(snap.visits.any((row) => row.id == created.visit.id), isFalse);
    expect(snap.labs.any((row) => row.visitId == created.visit.id), isFalse);
    expect(snap.referrals.any((row) => row.visitId == created.visit.id), isFalse);
    final queued = await repo.pendingSync();
    int indexOf(String table, String id) => queued.indexWhere((row) => row['table_name'] == table && row['record_id'] == id && row['operation'] == 'DELETE');
    final patientAt = indexOf('patients', created.patient.id);
    final visitAt = indexOf('visits', created.visit.id);
    expect(patientAt, isNonNegative);
    expect(visitAt, isNonNegative);
    expect(visitAt, lessThan(patientAt));
  });

  test('partner organization delete detaches links and falls back to HOPE', () async {
    final repo = HopeRepository(MemoryStore(), now: () => DateTime.utc(2026, 11, 29, 9));
    await repo.init();
    final partner = Organization(
      id: 'org-partner',
      nameEn: 'Nile Relief',
      nameAr: 'إغاثة النيل',
      shortCode: 'NILE',
      subtitleEn: null,
      subtitleAr: null,
      primaryColor: '#00695C',
      secondaryColor: '#E65100',
      logoData: null,
      contactEmail: null,
      contactPhone: null,
      partnershipStatus: 'Active',
      showHopeCobrand: true,
      isPrimary: false,
      updatedAt: DateTime.utc(2026, 11, 29),
    );
    await repo.saveOrganization(partner);
    await repo.saveSettings((await repo.load()).settings.copyWith(activeOrganizationId: partner.id));
    await repo.updateUser(id: 'user-doctor-twl', organizationId: partner.id);
    await repo.saveFinancial(FinancialRecord(
      id: 'FIN-PARTNER',
      kind: 'expense',
      category: 'medicines',
      amount: 25,
      currency: 'USD',
      recordDate: '2026-11-29',
      site: 'Tawila',
      organizationId: partner.id,
      partnerName: 'Nile',
      referenceNo: null,
      notes: null,
      createdAt: DateTime.utc(2026, 11, 29),
      updatedAt: DateTime.utc(2026, 11, 29),
    ));
    await repo.deleteOrganization(partner.id);
    final snap = await repo.load();
    expect(snap.organizations.any((org) => org.id == partner.id), isFalse);
    expect(snap.organizations.any((org) => org.id == kHopeOrgId), isTrue);
    expect(snap.settings.activeOrganizationId, kHopeOrgId);
    expect(snap.users.singleWhere((user) => user.id == 'user-doctor-twl').organizationId, isNull);
    expect(snap.financialRecords.singleWhere((row) => row.id == 'FIN-PARTNER').organizationId, isNull);
    expect(
      (await repo.pendingSync()).any((row) => row['table_name'] == 'organizations' && row['record_id'] == partner.id && row['operation'] == 'DELETE'),
      isTrue,
    );
    expect(() => repo.deleteOrganization(kHopeOrgId), throwsA(isA<HopeFailure>()));
  });

  test('reopening the database keeps rows', () async {
    final dir = await Directory.systemTemp.createTemp('hope-reopen');
    final path = p.join(dir.path, kHopeDatabaseFileName);
    final first = SqliteStore(pathOverride: path);
    await first.init();
    await first.upsert('patients', {
      'id': 'HCS-KEEP-1',
      'qr_code': 'HCS|HCS-KEEP-1',
      'full_name': 'يبقى',
      'full_name_en': 'Stays',
      'age': 6,
      'gender': 'Female',
      'location': 'Tawila',
      'created_at': '2026-11-29T00:00:00.000Z',
      'updated_at': '2026-11-29T00:00:00.000Z',
    });
    await first.close();

    final second = SqliteStore(pathOverride: path);
    await second.init();
    final row = (await second.all('patients')).singleWhere((item) => item['id'] == 'HCS-KEEP-1');
    expect(row['full_name'], 'يبقى');
    await second.close();
    await dir.delete(recursive: true);
  });

  test('upgrading a v1 database keeps patients and does not reseed over them', () async {
    final dir = await Directory.systemTemp.createTemp('hope-upgrade');
    final path = p.join(dir.path, kHopeDatabaseFileName);
    final created = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
CREATE TABLE users (
  id TEXT PRIMARY KEY,
  full_name TEXT,
  full_name_en TEXT,
  role TEXT,
  site TEXT,
  username TEXT UNIQUE,
  password_hash TEXT,
  password_salt TEXT,
  active INTEGER NOT NULL DEFAULT 1
)
''');
          await db.execute('''
CREATE TABLE patients (
  id TEXT PRIMARY KEY,
  full_name TEXT NOT NULL,
  full_name_en TEXT,
  qr_code TEXT,
  age INTEGER,
  gender TEXT,
  location TEXT,
  created_at TEXT,
  updated_at TEXT
)
''');
          await db.execute('''
CREATE TABLE visits (
  id TEXT PRIMARY KEY,
  patient_id TEXT NOT NULL,
  site TEXT NOT NULL,
  visit_date TEXT NOT NULL
)
''');
          await db.insert('users', {
            'id': 'user-kept',
            'full_name': 'محفوظ',
            'full_name_en': 'Kept Admin',
            'role': 'Admin',
            'site': 'All',
            'username': 'kept.admin',
            'password_hash': 'custom',
            'password_salt': 'custom-salt',
            'active': 1,
          });
          await db.insert('patients', {
            'id': 'HCS-KEEP-2',
            'full_name': 'مريض محفوظ',
            'full_name_en': 'Kept Patient',
            'location': 'Nyala',
          });
        },
      ),
    );
    await created.close();

    final store = SqliteStore(pathOverride: path);
    final repo = HopeRepository(store, now: () => DateTime.utc(2026, 11, 29, 9));
    await repo.init();
    final patients = await store.all('patients');
    expect(patients.singleWhere((row) => row['id'] == 'HCS-KEEP-2')['full_name'], 'مريض محفوظ');
    final users = await store.all('users');
    expect(users.any((row) => row['id'] == 'user-kept'), isTrue);
    expect(users.singleWhere((row) => row['id'] == 'user-kept')['full_name'], 'محفوظ');
    await seedCaravan(store, now: DateTime.utc(2026, 11, 29, 9));
    expect((await store.all('patients')).singleWhere((row) => row['id'] == 'HCS-KEEP-2')['full_name'], 'مريض محفوظ');
    await store.close();
    await dir.delete(recursive: true);
  });

  test('seed insert does not overwrite an existing id', () async {
    final store = MemoryStore();
    await store.init();
    await store.upsert('users', {'id': 'user-admin', 'full_name': 'اسمي', 'username': 'admin', 'role': 'Admin', 'active': 1});
    await seedInsert(store, 'users', {'id': 'user-admin', 'full_name': 'Demo', 'username': 'admin', 'role': 'Admin', 'active': 1});
    expect((await store.all('users')).single['full_name'], 'اسمي');
    await seedCaravan(store, now: DateTime.utc(2026, 11, 29));
    expect((await store.all('users')).single['full_name'], 'اسمي');
    expect(await store.all('patients'), isEmpty);
  });

  test('a legacy database file is copied into the documents directory', () async {
    final legacy = await Directory.systemTemp.createTemp('hope-legacy');
    final docs = await Directory.systemTemp.createTemp('hope-docs');
    final source = File(p.join(legacy.path, kHopeDatabaseFileName));
    await source.writeAsString('register-bytes');
    final wal = File('${source.path}-wal');
    await wal.writeAsString('wal-bytes');
    final located = await locateHopeDatabase(documentsDir: docs, legacyDir: legacy);
    expect(located, p.join(docs.path, kHopeDatabaseFileName));
    expect(await File(located).readAsString(), 'register-bytes');
    expect(await File('$located-wal').readAsString(), 'wal-bytes');
    expect(await source.exists(), isTrue);
    await legacy.delete(recursive: true);
    await docs.delete(recursive: true);
  });

  test('sync pull merges and never deletes unsynced local rows', () async {
    final repo = HopeRepository(MemoryStore(), now: () => DateTime.utc(2026, 11, 29, 9));
    await repo.init();
    await repo.store.upsert('patients', {
      'id': 'P-LOCAL-ONLY',
      'full_name': 'محلي فقط',
      'full_name_en': 'Local Only',
      'gender': 'Female',
      'location': 'Tawila',
      'created_at': '2026-11-29T00:00:00.000Z',
      'updated_at': '2026-11-29T00:00:00.000Z',
    });
    await repo.store.upsert('patients', {
      'id': 'P-PENDING',
      'full_name': 'بانتظار الرفع',
      'full_name_en': 'Pending',
      'gender': 'Male',
      'location': 'Tawila',
      'updated_at': '2026-01-01T00:00:00.000Z',
    });
    await repo.store.upsert('sync_queue', {
      'id': 'SYNC-PENDING',
      'table_name': 'patients',
      'record_id': 'P-PENDING',
      'operation': 'UPDATE',
      'payload': '{"id":"P-PENDING","full_name":"بانتظار الرفع"}',
      'created_at': '2026-11-29T00:00:00.000Z',
      'status': 'pending',
      'retry_count': 0,
    });
    final service = SyncService(
      client: MockClient((request) async {
        if (request.method == 'GET') {
          final table = request.url.path.split('/').last;
          if (table == 'patients') {
            return http.Response(
              '[{"id":"P-PENDING","full_name":"From Server","updated_at":"2026-12-01T00:00:00.000Z"},{"id":"P-REMOTE","full_name":"Remote","updated_at":"2026-11-01T00:00:00.000Z"}]',
              200,
            );
          }
          return http.Response('[]', 200);
        }
        return http.Response('', 500);
      }),
      settings: MemorySupabaseSettingsStore(),
    );
    final report = await service.pull(repo);
    expect(report.failed, 0);
    final localOnly = await repo.findRow('patients', 'P-LOCAL-ONLY');
    expect(localOnly!['full_name'], 'محلي فقط');
    expect((await repo.findRow('patients', 'P-PENDING'))!['full_name'], 'بانتظار الرفع');
    expect((await repo.findRow('patients', 'P-REMOTE'))!['full_name'], 'Remote');

    await repo.store.upsert('sync_queue', {
      'id': 'SYNC-FAIL',
      'table_name': 'patients',
      'record_id': 'P-LOCAL-ONLY',
      'operation': 'UPDATE',
      'payload': '{"id":"P-LOCAL-ONLY"}',
      'created_at': '2026-11-29T01:00:00.000Z',
      'status': 'pending',
      'retry_count': 0,
    });
    final pushed = await service.push(repo);
    expect(pushed.failed, greaterThan(0));
    final still = (await repo.store.all('sync_queue')).singleWhere((row) => row['id'] == 'SYNC-FAIL');
    expect(still['status'], 'error');
    expect(await repo.findRow('patients', 'P-LOCAL-ONLY'), isNotNull);
  });

  test('logout keeps the register and a backup merge does not delete local rows', () async {
    final repo = HopeRepository(MemoryStore(), now: () => DateTime.utc(2026, 11, 29, 9));
    await repo.init();
    await repo.resetUserPassword(id: 'user-admin', password: 'Test#Admin1');
    final app = AppController(repo: repo, syncService: _ScriptedSync(), sessionStore: _MemorySession());
    expect(await app.login(site: 'All', role: 'Admin', password: 'Test#Admin1'), isTrue);
    await app.syncIdle;
    final before = app.patients.length;
    final kept = app.patients.first;
    await app.logout();
    expect(app.user, isNull);
    expect((await repo.load()).patients.length, before);
    expect((await repo.findRow('patients', kept.id))!['full_name'], kept.fullName);

    final backup = await repo.exportBackup();
    await repo.store.upsert('patients', {
      'id': 'P-DEVICE-ONLY',
      'full_name': 'على الجهاز',
      'full_name_en': 'On device',
      'gender': 'Male',
      'location': 'Tawila',
      'updated_at': '2026-11-29T00:00:00.000Z',
    });
    final applied = await repo.mergeBackup(backup);
    expect(applied, greaterThan(0));
    expect(await repo.findRow('patients', 'P-DEVICE-ONLY'), isNotNull);
    expect((await repo.findRow('patients', kept.id))!['full_name'], kept.fullName);
  });

  test('theme mode stays in preferences across logout', () async {
    SharedPreferences.setMockInitialValues({});
    final store = SessionStore();
    expect(await store.readThemeMode(), ThemeMode.system);
    await store.writeThemeMode(ThemeMode.dark);
    expect(themeModeToStorage(await store.readThemeMode()), 'dark');
    await store.write(SessionData(
      userId: 'user-admin',
      site: 'All',
      arabic: true,
      loginAt: DateTime.now(),
    ));
    await store.clear();
    expect(await store.readThemeMode(), ThemeMode.dark);
    expect(await store.read(), isNull);
  });

  testWidgets('theme switcher changes the app and persists for every later launch', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});

    final repo = HopeRepository(MemoryStore(), now: () => DateTime.utc(2026, 11, 29, 9));
    await repo.init();
    await repo.resetUserPassword(id: 'user-viewer', password: 'Test#Role1');
    final session = SessionStore();
    final app = AppController(repo: repo, syncService: _ScriptedSync(), sessionStore: session);
    expect(await app.login(site: 'All', role: 'Viewer', password: 'Test#Role1'), isTrue);
    await app.syncIdle;
    app.ready = true;

    await tester.pumpWidget(HopeApp(controller: app));
    await tester.pump();
    app.selectShellTab(3);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('theme-mode-light')), findsOneWidget);
    expect(find.byKey(const Key('theme-mode-dark')), findsOneWidget);
    expect(find.byKey(const Key('theme-mode-system')), findsOneWidget);
    expect(find.text('فاتح'), findsOneWidget);
    expect(find.text('داكن'), findsOneWidget);
    expect(find.text('حسب النظام'), findsOneWidget);

    await tester.tap(find.byKey(const Key('theme-mode-dark')));
    await tester.pumpAndSettle();
    expect(app.themeMode, ThemeMode.dark);
    expect(Theme.of(tester.element(find.byType(AppShell))).brightness, Brightness.dark);
    expect(await session.readThemeMode(), ThemeMode.dark);

    final again = AppController(repo: repo, syncService: _ScriptedSync(), sessionStore: SessionStore());
    again.themeMode = await again.sessionStore.readThemeMode();
    expect(again.themeMode, ThemeMode.dark);

    await tester.tap(find.byKey(const Key('theme-mode-light')));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.byType(AppShell))).brightness, Brightness.light);
    expect(await SessionStore().readThemeMode(), ThemeMode.light);
  });
}

Future<AppController> _signedIn({
  required String role,
  required String site,
  required String userId,
}) async {
  final repo = HopeRepository(MemoryStore(), now: () => DateTime.utc(2026, 11, 29, 9));
  await repo.init();
  await repo.resetUserPassword(id: userId, password: 'Test#Role1');
  final app = AppController(repo: repo, syncService: _ScriptedSync(), sessionStore: _MemorySession());
  expect(await app.login(site: site, role: role, password: 'Test#Role1'), isTrue, reason: role);
  await app.syncIdle;
  app.ready = true;
  return app;
}

class _ScriptedSync extends SyncService {
  _ScriptedSync()
      : super(
          url: 'https://example.supabase.co',
          anonKey: 'publishable',
          client: MockClient((_) async => http.Response('[]', 200)),
          settings: MemorySupabaseSettingsStore(),
        );

  @override
  Future<SyncReport> synchronize(HopeRepository repo) async {
    return const SyncReport(
      configured: true,
      pushed: 0,
      failed: 0,
      pulled: 0,
      skipped: 0,
      offline: true,
      reachedServer: false,
      messageEn: 'No connection.',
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
  Future<bool> readArabic() async => true;

  @override
  Future<void> writeArabic(bool arabic) async {}
}

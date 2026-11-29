import 'package:flutter_test/flutter_test.dart';
import 'package:hope_caravan_app/clinical/catalog.dart';
import 'package:hope_caravan_app/clinical/lab_workflow.dart';
import 'package:hope_caravan_app/data/memory_store.dart';
import 'package:hope_caravan_app/data/repository.dart';
import 'package:hope_caravan_app/models/medical.dart';
import 'package:hope_caravan_app/services/session_store.dart';
import 'package:hope_caravan_app/services/supabase_settings.dart';
import 'package:hope_caravan_app/services/sync_service.dart';
import 'package:hope_caravan_app/state/app_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('role permission matrix covers all seven roles', () {
    const roles = ['Admin', 'MedicalDirector', 'Doctor', 'Nurse', 'Pharmacist', 'Lab', 'Viewer'];
    for (final role in roles) {
      expect(shellAllows(role, 'dashboard'), isTrue, reason: role);
      expect(shellAllows(role, 'reports'), isTrue, reason: role);
    }

    expect(shellAllows('Admin', 'settings'), isTrue);
    expect(shellAllows('Admin', 'finance'), isTrue);
    expect(shellAllows('Admin', 'clinic'), isTrue);
    expect(shellAllows('Admin', 'lab'), isTrue);
    expect(roleCanManageLab('Admin'), isTrue);

    expect(shellAllows('MedicalDirector', 'clinic'), isTrue);
    expect(shellAllows('MedicalDirector', 'pharmacy'), isTrue);
    expect(shellAllows('MedicalDirector', 'lab'), isTrue);
    expect(shellAllows('MedicalDirector', 'nutrition'), isTrue);
    expect(shellAllows('MedicalDirector', 'referrals'), isTrue);
    expect(shellAllows('MedicalDirector', 'directives'), isTrue);
    expect(shellAllows('MedicalDirector', 'medical-reports'), isTrue);
    expect(shellAllows('MedicalDirector', 'finance'), isTrue);
    expect(shellAllows('MedicalDirector', 'settings'), isFalse);
    expect(shellAllows('MedicalDirector', 'register'), isFalse);
    expect(roleCanManageLab('MedicalDirector'), isTrue);

    expect(shellAllows('Doctor', 'register'), isTrue);
    expect(shellAllows('Doctor', 'clinic'), isTrue);
    expect(shellAllows('Doctor', 'lab'), isTrue);
    expect(shellAllows('Doctor', 'nutrition'), isTrue);
    expect(shellAllows('Doctor', 'referrals'), isTrue);
    expect(shellAllows('Doctor', 'directives'), isTrue);
    expect(roleCan('Doctor', 'directives'), isFalse);
    expect(shellAllows('Doctor', 'pharmacy'), isFalse);
    expect(shellAllows('Doctor', 'settings'), isFalse);
    expect(roleCanManageLab('Doctor'), isFalse);

    expect(shellAllows('Nurse', 'register'), isTrue);
    expect(shellAllows('Nurse', 'nutrition'), isTrue);
    expect(shellAllows('Nurse', 'directives'), isTrue);
    expect(shellAllows('Nurse', 'clinic'), isFalse);
    expect(shellAllows('Nurse', 'pharmacy'), isFalse);
    expect(roleCanManageLab('Nurse'), isFalse);

    expect(shellAllows('Pharmacist', 'pharmacy'), isTrue);
    expect(shellAllows('Pharmacist', 'directives'), isTrue);
    expect(shellAllows('Pharmacist', 'register'), isFalse);
    expect(shellAllows('Pharmacist', 'lab'), isFalse);

    expect(shellAllows('Lab', 'lab'), isTrue);
    expect(shellAllows('Lab', 'directives'), isTrue);
    expect(roleCan('Lab', 'directives'), isTrue);
    expect(shellAllows('Lab', 'clinic'), isFalse);
    expect(shellAllows('Lab', 'pharmacy'), isFalse);
    expect(roleCanManageLab('Lab'), isTrue);

    expect(shellAllows('Viewer', 'finance'), isTrue);
    expect(shellAllows('Viewer', 'clinic'), isFalse);
    expect(shellAllows('Viewer', 'register'), isFalse);
    expect(shellAllows('Viewer', 'lab'), isFalse);
    expect(shellAllows('Viewer', 'pharmacy'), isFalse);
    expect(shellAllows('Viewer', 'directives'), isFalse);
    expect(shellAllows('Viewer', 'settings'), isFalse);
    expect(roleCanManageLab('Viewer'), isFalse);
  });

  test('hemoglobin under 7 is critical and under 11 is low', () {
    expect(hemoglobinAlert('6.4')?.flag, kFlagCritical);
    expect(hemoglobinAlert('8.2')?.flag, kFlagAbnormal);
    expect(hemoglobinAlert('12.1'), isNull);
    expect(labBucket('in_progress'), 'in_progress');
    expect(labBucket('done'), 'completed');
    expect(decodeLabNote(encodeLabNote(kFlagCritical, 'call the doctor')).flag, kFlagCritical);
  });

  test('lab technician can run the full bench and a viewer cannot write', () async {
    final repo = HopeRepository(MemoryStore(), now: () => DateTime(2026, 11, 29, 9));
    await repo.init();
    await repo.resetUserPassword(id: 'user-lab-twl', password: 'Test#LabTech1');
    await repo.resetUserPassword(id: 'user-viewer', password: 'Test#Viewer1');
    await repo.resetUserPassword(id: 'user-doctor-twl', password: 'Test#Doctor1');

    final offline = _ScriptedSync(const SyncReport(
      configured: true,
      pushed: 0,
      failed: 0,
      pulled: 0,
      skipped: 0,
      offline: true,
      reachedServer: false,
      messageEn: 'No connection.',
      messageAr: 'لا يوجد اتصال.',
    ));
    final app = AppController(repo: repo, syncService: offline, sessionStore: _MemorySession());
    expect(await app.login(site: 'Tawila', role: 'Lab', password: 'Test#LabTech1'), isTrue);
    expect(app.can('lab'), isTrue);
    expect(app.can('directives'), isTrue);
    expect(app.canManageLab, isTrue);
    expect(app.inventoryTabSection, 'lab');

    final pending = app.labWorklist.where((row) => row.visit.site == 'Tawila' && labBucket(row.request.status) == 'pending').first;
    expect(await app.startLab(visitId: pending.visit.id, testType: pending.request.testType), isTrue);
    expect(
      app.labWorklist.any((row) => row.visit.id == pending.visit.id && row.request.testType == pending.request.testType && row.request.status == kLabInProgress),
      isTrue,
    );
    expect(
      await app.saveLab(visitId: pending.visit.id, testType: pending.request.testType, result: 'Positive', unit: 'RDT', flag: kFlagAbnormal, notes: 'seen'),
      isTrue,
    );
    final saved = app.labsFor(pending.visit.id).singleWhere((row) => row.testType == pending.request.testType);
    expect(saved.notified, isTrue);
    expect(saved.acknowledged, isFalse);
    expect(decodeLabNote(saved.notes).flag, kFlagAbnormal);
    expect((await repo.pendingSync()).any((row) => row['table_name'] == 'lab_results'), isTrue);

    final patient = app.scopedPatients.first;
    expect(await app.orderWalkInLab(patientId: patient.id, tests: ['Hemoglobin', 'Cholera', 'Thick smear']), isTrue);
    final ordered = app.labWorklist.where((row) => row.visit.patientId == patient.id && row.request.testType == 'Hemoglobin').first;
    await app.startLab(visitId: ordered.visit.id, testType: 'Hemoglobin');
    expect(
      await app.saveLab(visitId: ordered.visit.id, testType: 'Hemoglobin', result: '6.2', unit: 'g/dL', flag: kFlagNormal, notes: 'pale'),
      isTrue,
    );
    expect(app.bannerEn, contains('critical'));
    final hb = app.labsFor(ordered.visit.id).singleWhere((row) => row.testType == 'Hemoglobin');
    expect(decodeLabNote(hb.notes).flag, kFlagCritical);
    expect(app.labWorklist.any((row) => row.request.testType == 'Cholera'), isTrue);
    expect(app.labWorklist.any((row) => row.request.testType == 'Thick smear'), isTrue);

    final directive = await repo.saveDirective(MedicalDirective(
      id: '',
      title: 'Recheck RDTs',
      body: 'Run a second test on every positive.',
      targetRole: 'Lab',
      targetSite: 'Tawila',
      priority: 'Urgent',
      status: 'Open',
      authorId: 'user-director',
      statusNote: null,
      acknowledgedBy: null,
      createdAt: null,
      updatedAt: null,
    ));
    await app.reload();
    expect(app.directivesForCurrentUser().any((row) => row.id == directive.id), isTrue);
    expect(await app.acknowledgeDirective(id: directive.id, status: 'Acknowledged', note: 'Seen'), isTrue);
    final stored = (await repo.load()).directives.singleWhere((row) => row.id == directive.id);
    expect(stored.status, 'Acknowledged');

    expect(await app.login(site: 'Tawila', role: 'Viewer', password: 'Test#Viewer1'), isTrue);
    expect(app.can('lab'), isFalse);
    expect(app.can('reports'), isTrue);
    expect(app.isViewer, isTrue);
    expect(await app.saveLab(visitId: pending.visit.id, testType: 'Malaria', result: 'Negative', unit: 'RDT'), isFalse);
    expect(await app.orderWalkInLab(patientId: patient.id, tests: ['Malaria']), isFalse);

    expect(await app.login(site: 'Tawila', role: 'Doctor', password: 'Test#Doctor1'), isTrue);
    expect(app.can('lab'), isTrue);
    expect(app.canManageLab, isFalse);
    expect(await app.startLab(visitId: pending.visit.id, testType: 'Malaria'), isFalse);
  });

  test('refresh reloads locally and reports a sync when the server answers', () async {
    final repo = HopeRepository(MemoryStore(), now: () => DateTime(2026, 11, 29, 9));
    await repo.init();
    await repo.resetUserPassword(id: 'user-admin', password: 'Test#Admin1');
    final offline = _ScriptedSync(const SyncReport(
      configured: true,
      pushed: 0,
      failed: 0,
      pulled: 0,
      skipped: 0,
      offline: true,
      reachedServer: false,
      messageEn: 'No connection.',
      messageAr: 'لا يوجد اتصال.',
    ));
    final app = AppController(repo: repo, syncService: offline, sessionStore: _MemorySession());
    expect(await app.login(site: 'Tawila', role: 'Admin', password: 'Test#Admin1'), isTrue);
    await app.syncIdle;
    final before = offline.calls;
    final local = await app.refreshNow();
    expect(local.offline, isTrue);
    expect(local.synced, isFalse);
    expect(local.messageEn, 'Offline. Local register refreshed.');
    expect(local.messageAr, contains('المحلي'));
    expect(offline.calls, before + 1);
    expect(app.patients, isNotEmpty);

    offline.report = const SyncReport(
      configured: true,
      pushed: 2,
      failed: 0,
      pulled: 3,
      skipped: 0,
      offline: false,
      reachedServer: true,
      messageEn: 'Synced.',
      messageAr: 'تمت.',
    );
    final live = await app.refreshNow();
    expect(live.synced, isTrue);
    expect(live.offline, isFalse);
    expect(live.pushed, 2);
    expect(live.pulled, 3);
    expect(live.messageEn, 'Synced 5 record(s).');
    expect(live.messageAr, 'تمت مزامنة 5 سجل.');
  });
}

class _ScriptedSync extends SyncService {
  _ScriptedSync(this.report)
      : super(
          url: 'https://example.supabase.co',
          anonKey: 'publishable',
          client: MockClient((_) async => http.Response('[]', 200)),
          settings: MemorySupabaseSettingsStore(),
        );

  SyncReport report;
  int calls = 0;

  @override
  Future<SyncReport> synchronize(HopeRepository repo) async {
    calls++;
    return report;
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

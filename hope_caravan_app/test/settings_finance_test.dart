import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hope_caravan_app/data/memory_store.dart';
import 'package:hope_caravan_app/data/repository.dart';
import 'package:hope_caravan_app/data/sqlite_migration.dart';
import 'package:hope_caravan_app/data/sync_codec.dart';
import 'package:hope_caravan_app/models/settings.dart';
import 'package:hope_caravan_app/security/password.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('system settings, users, and a password reset stay on the device queue', () async {
    final repo = HopeRepository(MemoryStore(), now: () => DateTime.utc(2026, 11, 29, 8));
    await repo.init();
    final initial = await repo.load();
    expect(initial.settings.sites.map((site) => site.id), containsAll(['Tawila', 'El Fasher', 'El Geneina', 'Zalingei', 'Nyala']));
    expect(initial.settings.sites.every((site) => site.enabled), isTrue);
    expect(initial.organizations.single.id, kHopeOrgId);
    expect(initial.settings.autoSyncOnWrite, isTrue);

    final sites = [
      for (final site in initial.settings.sites)
        site.id == 'Nyala'
            ? OperationalSite(
                id: site.id,
                en: site.en,
                ar: site.ar,
                code: site.code,
                enabled: false,
                camps: site.camps,
                hospital: site.hospital,
              )
            : site,
      const OperationalSite(id: 'Sortony', en: 'Sortony', ar: 'سرتوني', code: 'SOR', enabled: true, hospital: 'Sortony Clinic'),
    ];
    await repo.saveSettings(initial.settings.copyWith(
      appNameEn: 'Partner Clinic',
      appNameAr: 'عيادة الشريك',
      defaultLanguage: 'en',
      sites: sites,
      moduleLab: false,
      epidemicAlertThreshold: 8,
      lowStockThreshold: 12,
      expiryWarningDays: 30,
      autoSyncOnWrite: false,
      currency: 'SDG',
      grantCode: 'DAR-12',
      primaryDonor: 'Example Donor',
      totalAllocatedBudget: 25000,
      financialOfficer: 'finance@example.org',
      bankDetails: 'SD00 HOPE 0001',
    ));

    final saved = await repo.load();
    expect(saved.settings.appNameEn, 'Partner Clinic');
    expect(saved.settings.defaultLanguage, 'en');
    expect(saved.settings.moduleLab, isFalse);
    expect(saved.settings.moduleClinic, isTrue);
    expect(saved.settings.epidemicAlertThreshold, 8);
    expect(saved.settings.lowStockThreshold, 12);
    expect(saved.settings.expiryWarningDays, 30);
    expect(saved.settings.autoSyncOnWrite, isFalse);
    expect(saved.settings.currency, 'SDG');
    expect(saved.settings.totalAllocatedBudget, 25000);
    expect(saved.settings.enabledSites.map((site) => site.id), isNot(contains('Nyala')));
    expect(saved.settings.enabledSites.map((site) => site.id), contains('Sortony'));
    expect((await repo.pendingSync()).any((row) => row['table_name'] == 'system_settings'), isTrue);

    final created = await repo.createUser(
      fullName: 'ممرضة جديدة',
      fullNameEn: 'New Nurse',
      role: 'Nurse',
      site: 'Tawila',
      username: 'nurse.new',
      password: 'Secret1',
      organizationId: kHopeOrgId,
    );
    expect(await repo.login(site: 'Tawila', role: 'Nurse', password: 'Secret1'), isNotNull);
    await repo.resetUserPassword(id: created.id, password: 'Changed1');
    expect(await repo.login(site: 'Tawila', role: 'Nurse', password: 'Secret1'), isNull);
    final again = await repo.login(site: 'Tawila', role: 'Nurse', password: 'Changed1');
    expect(again?.organizationId, kHopeOrgId);
    await repo.updateUser(id: created.id, active: false);
    expect(await repo.login(site: 'Tawila', role: 'Nurse', password: 'Changed1'), isNull);
    final queued = await repo.pendingSync();
    expect(queued.where((row) => row['table_name'] == 'users'), isNotEmpty);
  });

  test('financial summary uses the allocated budget and ignores other currencies', () {
    final summary = summarizeFinances(
      allocated: 10000,
      currency: 'USD',
      records: [
        FinancialRecord.fromMap({
          'id': 'in-1',
          'kind': 'inflow',
          'category': 'partner_cofunding',
          'amount': 4000,
          'currency': 'USD',
          'record_date': '2026-11-01',
        }),
        FinancialRecord.fromMap({
          'id': 'ex-1',
          'kind': 'expense',
          'category': 'medicines',
          'amount': 1500,
          'currency': 'USD',
          'record_date': '2026-11-02',
        }),
        FinancialRecord.fromMap({
          'id': 'ex-2',
          'kind': 'expense',
          'category': 'logistics_fuel',
          'amount': 1000,
          'currency': 'USD',
          'record_date': '2026-11-03',
        }),
        FinancialRecord.fromMap({
          'id': 'ex-sdg',
          'kind': 'expense',
          'category': 'medicines',
          'amount': 9000,
          'currency': 'SDG',
          'record_date': '2026-11-03',
        }),
      ],
    );
    expect(summary.allocated, 10000);
    expect(summary.grantsReceived, 4000);
    expect(summary.spent, 2500);
    expect(summary.remaining, 7500);
    expect(summary.burnRatePercent, 25);
    expect(summary.expenseByCategory['medicines'], 1500);
    expect(summary.expenseByCategory['logistics_fuel'], 1000);
    expect(summary.hasData, isTrue);

    final grantsOnly = summarizeFinances(
      allocated: 0,
      currency: 'EUR',
      records: [
        FinancialRecord.fromMap({
          'id': 'in-2',
          'kind': 'inflow',
          'category': 'other',
          'amount': 400,
          'currency': 'EUR',
          'record_date': '2026-11-01',
        }),
        FinancialRecord.fromMap({
          'id': 'ex-3',
          'kind': 'expense',
          'category': 'equipment',
          'amount': 100,
          'currency': 'EUR',
          'record_date': '2026-11-02',
        }),
      ],
    );
    expect(grantsOnly.remaining, 300);
    expect(grantsOnly.burnRatePercent, 25);

    expect(summarizeFinances(allocated: 0, currency: 'USD', records: const []).hasData, isFalse);
  });

  test('partner branding follows the device for an admin and the user organization otherwise', () async {
    final repo = HopeRepository(MemoryStore(), now: () => DateTime.utc(2026, 11, 29, 8));
    await repo.init();
    final partner = Organization(
      id: 'org-partner',
      nameEn: 'Nile Relief',
      nameAr: 'إغاثة النيل',
      shortCode: 'NILE',
      subtitleEn: 'Field clinic',
      subtitleAr: 'عيادة ميدانية',
      primaryColor: '#00695C',
      secondaryColor: '#E65100',
      logoData: 'data:image/png;base64,aGVsbG8=',
      contactEmail: 'nile@example.org',
      contactPhone: '+249000',
      partnershipStatus: 'Pilot',
      showHopeCobrand: true,
      isPrimary: false,
      updatedAt: DateTime.utc(2026, 11, 29),
    );
    await repo.saveOrganization(partner);
    await repo.saveSettings((await repo.load()).settings.copyWith(activeOrganizationId: partner.id));
    final stored = (await repo.load()).organizations.singleWhere((org) => org.id == partner.id);
    expect(stored.primaryColor, '#00695C');
    expect(stored.logoData, contains('aGVsbG8'));
    expect(decodeLogoData(stored.logoData), isNotNull);

    final orgs = (await repo.load()).organizations;
    expect(
      resolveBranding(organizations: orgs, deviceOrganizationId: partner.id, adminUsesDevice: true).id,
      partner.id,
    );
    expect(
      resolveBranding(
        organizations: orgs,
        deviceOrganizationId: partner.id,
        userOrganizationId: kHopeOrgId,
      ).id,
      kHopeOrgId,
    );
    expect(
      resolveBranding(organizations: orgs, deviceOrganizationId: partner.id).shortCode,
      'NILE',
    );
    expect(syncRank('organizations') < syncRank('users'), isTrue);
    expect(syncRank('financial_records') > syncRank('pharmacy_dispensing'), isTrue);
  });

  test('sqlite v1 database upgrades to v2 without losing rows', () async {
    final path = p.join(Directory.systemTemp.path, 'hope-v1-${DateTime.now().microsecondsSinceEpoch}.db');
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
  role TEXT CHECK (role IN ('Admin', 'Doctor', 'Nurse', 'Pharmacist', 'Lab', 'Viewer')),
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
  qr_code TEXT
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
          await db.execute('''
CREATE TABLE referrals (
  id TEXT PRIMARY KEY,
  visit_id TEXT,
  hospital_name TEXT,
  reason TEXT,
  status TEXT CHECK (status IN ('Pending', 'Arrived', 'Completed')),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
)
''');
          await db.insert('users', {
            'id': 'user-admin',
            'full_name': 'مدير',
            'role': 'Admin',
            'site': 'All',
            'username': 'admin',
            'active': 1,
          });
          await db.insert('patients', {'id': 'HCS-TWL-0001', 'full_name': 'طفل', 'qr_code': 'HCS|HCS-TWL-0001'});
          await db.insert('referrals', {
            'id': 'REF-1',
            'hospital_name': 'Tawila Rural Hospital',
            'reason': 'Review',
            'status': 'Pending',
          });
        },
      ),
    );
    await created.close();

    final upgraded = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onUpgrade: (db, oldVersion, newVersion) async {
          expect(oldVersion, 1);
          await applySqliteV2Upgrade(db, now: DateTime.utc(2026, 11, 29));
        },
      ),
    );
    final patient = (await upgraded.query('patients')).single;
    expect(patient['full_name'], 'طفل');
    final admin = (await upgraded.query('users', where: 'id = ?', whereArgs: ['user-admin'])).single;
    expect(admin['role'], 'Admin');
    expect(admin['organization_id'], isNull);
    final columns = await upgraded.rawQuery('PRAGMA table_info(users)');
    expect(columns.any((row) => row['name'] == 'organization_id'), isTrue);
    await upgraded.insert('users', {
      'id': 'user-director',
      'full_name': 'د. المدير الطبي العام',
      'full_name_en': 'General Medical Director',
      'role': 'MedicalDirector',
      'site': 'All',
      'username': 'director',
      'password_hash': hashPassword(kDemoPassword, 'hcs-director'),
      'password_salt': 'hcs-director',
      'active': 1,
    });
    expect((await upgraded.query('users', where: 'username = ?', whereArgs: ['director'])).single['role'], 'MedicalDirector');
    await upgraded.update('referrals', {'status': 'Escalated'}, where: 'id = ?', whereArgs: ['REF-1']);
    expect((await upgraded.query('referrals')).single['status'], 'Escalated');
    expect(await upgraded.query('organizations'), isNotEmpty);
    expect(await upgraded.query('system_settings'), isNotEmpty);
    await upgraded.insert('financial_records', {
      'id': 'FIN-1',
      'kind': 'expense',
      'category': 'medicines',
      'amount': 10,
      'currency': 'USD',
      'record_date': '2026-11-29',
    });
    await upgraded.insert('medical_directives', {
      'id': 'DIR-1',
      'title': 'ORS watch',
      'body': 'Count sachets tonight.',
      'target_role': 'Pharmacist',
      'target_site': 'Tawila',
      'priority': 'Urgent',
      'status': 'Open',
    });
    expect(await upgraded.query('medical_reports'), isEmpty);
    await upgraded.close();
    await File(path).delete();
  });
}

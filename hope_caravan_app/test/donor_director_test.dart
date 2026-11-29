import 'package:flutter_test/flutter_test.dart';
import 'package:hope_caravan_app/clinical/catalog.dart';
import 'package:hope_caravan_app/data/memory_store.dart';
import 'package:hope_caravan_app/data/repository.dart';
import 'package:hope_caravan_app/models/medical.dart';
import 'package:hope_caravan_app/models/records.dart';
import 'package:hope_caravan_app/models/settings.dart';
import 'package:hope_caravan_app/reports/donor_analytics.dart';

void main() {
  test('MedicalDirector can supervise clinical modules and not system settings', () async {
    expect(roleCan('MedicalDirector', 'clinic'), isTrue);
    expect(roleCan('MedicalDirector', 'pharmacy'), isTrue);
    expect(roleCan('MedicalDirector', 'lab'), isTrue);
    expect(roleCan('MedicalDirector', 'nutrition'), isTrue);
    expect(roleCan('MedicalDirector', 'referrals'), isTrue);
    expect(roleCan('MedicalDirector', 'reports'), isTrue);
    expect(roleCan('MedicalDirector', 'directives'), isTrue);
    expect(roleCan('MedicalDirector', 'medical-reports'), isTrue);
    expect(roleCan('MedicalDirector', 'settings'), isFalse);
    expect(roleCan('MedicalDirector', 'register'), isFalse);
    expect(roleCan('Viewer', 'clinic'), isFalse);
    expect(roleCan('Doctor', 'directives'), isFalse);

    final repo = HopeRepository(MemoryStore(), now: () => DateTime.utc(2026, 11, 29, 9));
    await repo.init();
    await repo.resetUserPassword(id: 'user-director', password: 'Test#Director1');
    final director = await repo.login(site: 'Nyala', role: 'MedicalDirector', password: 'Test#Director1');
    expect(director, isNotNull);
    expect(director!.site, 'All');
    expect(director.fullName, 'د. المدير الطبي العام');

    final sent = await repo.saveDirective(MedicalDirective(
      id: '',
      title: 'Night malaria check',
      body: 'Review every positive RDT before midnight.',
      targetRole: 'Doctor',
      targetSite: 'Tawila',
      priority: 'Urgent',
      status: 'Open',
      authorId: director.id,
      statusNote: null,
      acknowledgedBy: null,
      createdAt: null,
      updatedAt: null,
    ));
    final allSites = await repo.saveDirective(const MedicalDirective(
      id: 'DIR-ALL',
      title: 'All pharmacies',
      body: 'Report ORS before noon.',
      targetRole: 'Pharmacist',
      targetSite: 'All',
      priority: 'Normal',
      status: 'Open',
      authorId: 'user-director',
      statusNote: null,
      acknowledgedBy: null,
      createdAt: null,
      updatedAt: null,
    ));

    expect(directiveVisibleTo(role: 'Doctor', site: 'Tawila', directive: sent), isTrue);
    expect(directiveVisibleTo(role: 'Doctor', site: 'Nyala', directive: sent), isFalse);
    expect(directiveVisibleTo(role: 'Nurse', site: 'Tawila', directive: sent), isFalse);
    expect(directiveVisibleTo(role: 'Pharmacist', site: 'Zalingei', directive: allSites), isTrue);
    expect(directiveVisibleTo(role: 'Viewer', site: 'All', directive: sent), isFalse);
    expect(directiveVisibleTo(role: 'MedicalDirector', site: 'All', directive: sent), isTrue);
    expect(directiveVisibleTo(role: 'Admin', site: 'All', directive: allSites), isTrue);

    await repo.updateDirectiveStatus(id: sent.id, status: 'Acknowledged', actorId: 'user-doctor-twl', note: 'Seen on the ward');
    final stored = MedicalDirective.fromMap((await repo.findRow('medical_directives', sent.id))!);
    expect(stored.status, 'Acknowledged');
    expect(stored.statusNote, 'Seen on the ward');
    expect(stored.acknowledgedBy, 'user-doctor-twl');
    expect((await repo.pendingSync()).any((row) => row['table_name'] == 'medical_directives'), isTrue);

    final report = await repo.saveMedicalReport(MedicalReport(
      id: '',
      title: 'Week 48 supervision',
      site: 'All',
      periodStart: '2026-11-23',
      periodEnd: '2026-11-29',
      clinicalLoad: 'Busy malaria week',
      epidemicWarnings: 'Watch El Fasher',
      drugShortages: 'ORS low in Nyala',
      labTurnaround: 'Same day',
      referralBottlenecks: 'Two pending',
      recommendations: 'Move RUTF to Geneina',
      authorId: director.id,
      createdAt: null,
      updatedAt: null,
    ));
    expect((await repo.load()).medicalReports.single.id, report.id);
    expect((await repo.pendingSync()).any((row) => row['table_name'] == 'medical_reports'), isTrue);
  });

  test('donor analytics drills into site, partner, time, and cost', () {
    final today = DateTime(2026, 11, 29);
    final patients = [
      Patient.fromMap({'id': 'P1', 'full_name': 'طفل', 'full_name_en': 'Child', 'age': 2, 'gender': 'Male', 'location': 'Tawila'}),
      Patient.fromMap({'id': 'P2', 'full_name': 'بالغة', 'full_name_en': 'Adult', 'age': 30, 'gender': 'Female', 'location': 'Tawila'}),
      Patient.fromMap({'id': 'P3', 'full_name': 'نيالا', 'full_name_en': 'Nyala', 'age': 6, 'gender': 'Male', 'location': 'Nyala'}),
    ];
    final visits = [
      VisitRec.fromMap({
        'id': 'V1',
        'patient_id': 'P1',
        'site': 'Tawila',
        'visit_date': '2026-11-29',
        'triage_color': 'red',
        'icd10_code': 'B50.9',
        'diagnosis': 'Malaria',
        'doctor_id': 'doc-hope',
      }),
      VisitRec.fromMap({
        'id': 'V2',
        'patient_id': 'P2',
        'site': 'Tawila',
        'visit_date': '2026-11-29',
        'triage_color': 'yellow',
        'icd10_code': 'A09',
        'diagnosis': 'Diarrhea',
        'doctor_id': 'doc-partner',
      }),
      VisitRec.fromMap({
        'id': 'V3',
        'patient_id': 'P3',
        'site': 'Nyala',
        'visit_date': '2026-11-10',
        'triage_color': 'green',
        'diagnosis': 'Wound',
        'doctor_id': 'doc-hope',
      }),
    ];
    final nutrition = [
      NutritionRec.fromMap({
        'id': 'N1',
        'visit_id': 'V1',
        'nutrition_status': 'SAM',
        'referred_to_otp': 1,
        'needs_inpatient': 0,
        'oedema': 0,
      }),
      NutritionRec.fromMap({
        'id': 'N2',
        'visit_id': 'V2',
        'nutrition_status': 'MAM',
        'referred_to_otp': 0,
        'needs_inpatient': 0,
        'oedema': 0,
      }),
    ];
    final stock = [
      StockItem.fromMap({
        'id': 'STK-ORS',
        'drug_name': 'ORS sachet',
        'quantity_in': 10,
        'quantity_out': 8,
        'site': 'Tawila',
        'expiry_date': '2026-12-10',
        'min_level': 20,
      }),
    ];
    final dispenses = [
      DispenseRec.fromMap({
        'id': 'D1',
        'drug_id': 'STK-ORS',
        'quantity': 5,
        'dispensed_at': '2026-11-29T15:00:00',
      }),
    ];
    final referrals = [
      ReferralRec.fromMap({
        'id': 'R1',
        'visit_id': 'V1',
        'hospital_name': 'Tawila Rural Hospital',
        'reason': 'SAM',
        'status': 'Pending',
        'created_at': '2026-11-29T15:00:00',
      }),
    ];
    final money = [
      FinancialRecord.fromMap({
        'id': 'F1',
        'kind': 'expense',
        'category': 'medicines',
        'amount': 100,
        'currency': 'USD',
        'record_date': '2026-11-29',
        'site': 'Tawila',
        'organization_id': 'org-hope',
      }),
      FinancialRecord.fromMap({
        'id': 'F2',
        'kind': 'expense',
        'category': 'logistics_fuel',
        'amount': 40,
        'currency': 'USD',
        'record_date': '2026-11-29',
        'site': 'Nyala',
        'organization_id': 'org-partner',
      }),
    ];
    final users = [
      AppUser.fromMap({'id': 'doc-hope', 'role': 'Doctor', 'site': 'Tawila', 'username': 'a', 'organization_id': 'org-hope', 'active': 1}),
      AppUser.fromMap({'id': 'doc-partner', 'role': 'Doctor', 'site': 'Tawila', 'username': 'b', 'organization_id': 'org-partner', 'active': 1}),
    ];

    final todayAll = buildDonorAnalytics(
      patients: patients,
      visits: visits,
      nutrition: nutrition,
      dispenses: dispenses,
      stock: stock,
      referrals: referrals,
      financialRecords: money,
      users: users,
      allocatedBudget: 1000,
      currency: 'USD',
      lowStockThreshold: 5,
      expiryWarningDays: 60,
      today: today,
    );
    expect(todayAll.patients, 2);
    expect(todayAll.childrenUnderFive, 1);
    expect(todayAll.diagnoses['B50.9 Malaria'], 1);
    expect(todayAll.ageBands['0-4'], 1);
    expect(todayAll.ageBands['15-49'], 1);
    expect(todayAll.gender['Male'], 1);
    expect(todayAll.gender['Female'], 1);
    expect(todayAll.triage['red'], 1);
    expect(todayAll.triage['yellow'], 1);
    expect(todayAll.sam, 1);
    expect(todayAll.mam, 1);
    expect(todayAll.rutfEnrollment, 1);
    expect(todayAll.highRisk, 1);
    expect(todayAll.drugsDispensed, 5);
    expect(todayAll.lowStock, isNotEmpty);
    expect(todayAll.nearExpiry.single.drugName, 'ORS sachet');
    expect(todayAll.referralsByStatus['Pending'], 1);
    expect(todayAll.referralsByUrgency['red'], 1);
    expect(todayAll.finance.spent, 140);
    expect(todayAll.costPerPatient, 70);
    expect(todayAll.spendBySite['Tawila'], 100);
    expect(todayAll.sites.map((row) => row.site), ['Tawila']);

    final tawila = buildDonorAnalytics(
      patients: patients,
      visits: visits,
      nutrition: nutrition,
      dispenses: dispenses,
      stock: stock,
      referrals: referrals,
      financialRecords: money,
      users: users,
      allocatedBudget: 1000,
      currency: 'USD',
      lowStockThreshold: 5,
      expiryWarningDays: 60,
      today: today,
      site: 'Tawila',
      range: DonorRange.all,
    );
    expect(tawila.patients, 2);
    expect(tawila.spendBySite.containsKey('Nyala'), isFalse);

    final whole = buildDonorAnalytics(
      patients: patients,
      visits: visits,
      nutrition: nutrition,
      dispenses: dispenses,
      stock: stock,
      referrals: referrals,
      financialRecords: money,
      users: users,
      allocatedBudget: 1000,
      currency: 'USD',
      lowStockThreshold: 5,
      expiryWarningDays: 60,
      today: today,
      range: DonorRange.all,
    );
    expect(whole.patients, 3);
    expect(whole.sites.length, 2);

    final partner = buildDonorAnalytics(
      patients: patients,
      visits: visits,
      nutrition: nutrition,
      dispenses: dispenses,
      stock: stock,
      referrals: referrals,
      financialRecords: money,
      users: users,
      allocatedBudget: 0,
      currency: 'USD',
      lowStockThreshold: 5,
      expiryWarningDays: 60,
      today: today,
      organizationId: 'org-partner',
      range: DonorRange.all,
    );
    expect(partner.patients, 1);
    expect(partner.diagnoses.keys.single, contains('Diarrhea'));
    expect(partner.finance.spent, 40);
    expect(partner.costPerPatient, 40);
  });
}

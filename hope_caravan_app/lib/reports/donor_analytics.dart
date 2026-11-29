import '../data/format.dart';
import '../models/records.dart';
import '../models/settings.dart';

enum DonorRange { today, week, month, all }

class SiteComparisonRow {
  const SiteComparisonRow({
    required this.site,
    required this.patients,
    required this.red,
    required this.sam,
    required this.referrals,
  });

  final String site;
  final int patients;
  final int red;
  final int sam;
  final int referrals;
}

class SupplyNote {
  const SupplyNote({
    required this.drugName,
    required this.site,
    required this.available,
    required this.expiry,
    required this.expired,
  });

  final String drugName;
  final String site;
  final int available;
  final String? expiry;
  final bool expired;
}

class DonorAnalytics {
  const DonorAnalytics({
    required this.patients,
    required this.childrenUnderFive,
    required this.diagnoses,
    required this.ageBands,
    required this.gender,
    required this.triage,
    required this.sites,
    required this.sam,
    required this.mam,
    required this.rutfEnrollment,
    required this.highRisk,
    required this.drugs,
    required this.drugsDispensed,
    required this.lowStock,
    required this.nearExpiry,
    required this.referralsByStatus,
    required this.referralsByUrgency,
    required this.referrals,
    required this.finance,
    required this.spendBySite,
    required this.costPerPatient,
  });

  final int patients;
  final int childrenUnderFive;
  final Map<String, int> diagnoses;
  final Map<String, int> ageBands;
  final Map<String, int> gender;
  final Map<String, int> triage;
  final List<SiteComparisonRow> sites;
  final int sam;
  final int mam;
  final int rutfEnrollment;
  final int highRisk;
  final Map<String, int> drugs;
  final int drugsDispensed;
  final List<SupplyNote> lowStock;
  final List<SupplyNote> nearExpiry;
  final Map<String, int> referralsByStatus;
  final Map<String, int> referralsByUrgency;
  final int referrals;
  final FinancialSummary finance;
  final Map<String, double> spendBySite;
  final double? costPerPatient;
}

/// Donor drill-down for one site, partner, and time window.
///
/// Clinical rows are shared across partners until a visit is attributed to a
/// user who belongs to an organization. After that, a partner filter keeps
/// only visits recorded by that organization's staff. Money is always filtered
/// by the partner when one is selected.
DonorAnalytics buildDonorAnalytics({
  required List<Patient> patients,
  required List<VisitRec> visits,
  required List<NutritionRec> nutrition,
  required List<DispenseRec> dispenses,
  required List<StockItem> stock,
  required List<ReferralRec> referrals,
  required List<FinancialRecord> financialRecords,
  required List<AppUser> users,
  required double allocatedBudget,
  required String currency,
  required int lowStockThreshold,
  required int expiryWarningDays,
  required DateTime today,
  String site = 'All',
  String organizationId = 'All',
  DonorRange range = DonorRange.today,
}) {
  final start = _rangeStart(today, range);
  final end = DateTime(today.year, today.month, today.day);
  bool inWindow(String? day) {
    if (start == null) return true;
    if (day == null || day.length < 10) return false;
    final parsed = DateTime.tryParse(day.substring(0, 10));
    if (parsed == null) return false;
    final date = DateTime(parsed.year, parsed.month, parsed.day);
    return !date.isBefore(start) && !date.isAfter(end);
  }

  final orgUsers = <String, String>{};
  for (final user in users) {
    final org = user.organizationId;
    if (org != null && org.isNotEmpty) orgUsers[user.id] = org;
  }
  final orgFilter = organizationId == 'All' || organizationId.isEmpty ? null : organizationId;
  final attributeClinical = orgFilter != null && orgUsers.isNotEmpty;

  bool siteOk(String? value) => site == 'All' || value == site;

  bool visitOk(VisitRec visit) {
    if (!siteOk(visit.site) || !inWindow(visit.visitDate)) return false;
    if (!attributeClinical) return true;
    final doctorOrg = visit.doctorId == null ? null : orgUsers[visit.doctorId!];
    final patient = _patient(patients, visit.patientId);
    final creatorOrg = patient?.createdBy == null ? null : orgUsers[patient!.createdBy!];
    return doctorOrg == orgFilter || creatorOrg == orgFilter;
  }

  final chosenVisits = visits.where(visitOk).toList();
  final visitIds = chosenVisits.map((visit) => visit.id).toSet();
  final patientIds = chosenVisits.map((visit) => visit.patientId).toSet();
  final chosenPatients = patients.where((patient) => patientIds.contains(patient.id)).toList();

  final diagnoses = <String, int>{};
  final ageBands = <String, int>{'0-4': 0, '5-14': 0, '15-49': 0, '50+': 0, 'Unknown': 0};
  final gender = <String, int>{'Male': 0, 'Female': 0, 'Unknown': 0};
  final triage = <String, int>{'red': 0, 'yellow': 0, 'green': 0};
  for (final visit in chosenVisits) {
    final label = (visit.icd10Code == null || visit.icd10Code!.isEmpty)
        ? (visit.diagnosis ?? '')
        : '${visit.icd10Code} ${visit.diagnosis ?? ''}'.trim();
    if (label.isNotEmpty) diagnoses[label] = (diagnoses[label] ?? 0) + 1;
    final color = visit.triageColor;
    if (color == 'red' || color == 'yellow' || color == 'green') {
      triage[color!] = (triage[color] ?? 0) + 1;
    }
  }
  for (final patient in chosenPatients) {
    final years = patient.age ?? ((patient.ageMonths ?? -1) >= 0 ? (patient.ageMonths! ~/ 12) : null);
    final band = years == null
        ? 'Unknown'
        : years < 5
            ? '0-4'
            : years < 15
                ? '5-14'
                : years < 50
                    ? '15-49'
                    : '50+';
    ageBands[band] = (ageBands[band] ?? 0) + 1;
    final sex = patient.gender == 'Male' || patient.gender == 'Female' ? patient.gender! : 'Unknown';
    gender[sex] = (gender[sex] ?? 0) + 1;
  }

  final nutritionRows = nutrition.where((row) {
    if (row.visitId == null || !visitIds.contains(row.visitId)) return false;
    return true;
  });
  final sam = nutritionRows.where((row) => row.status == 'SAM').length;
  final mam = nutritionRows.where((row) => row.status == 'MAM').length;
  final rutf = nutritionRows.where((row) => row.referToOtp).length;
  final highRisk = nutritionRows.where((row) => row.status == 'SAM' || row.needsInpatient || row.oedema).length;

  final drugs = <String, int>{};
  var drugTotal = 0;
  final stockById = {for (final item in stock) item.id: item};
  for (final row in dispenses) {
    final when = row.dispensedAt == null ? null : localDate(row.dispensedAt!);
    if (!inWindow(when)) continue;
    final item = row.drugId == null ? null : stockById[row.drugId!];
    if (!siteOk(item?.site)) continue;
    final name = item?.drugName ?? row.drugId ?? 'Medicine';
    drugs[name] = (drugs[name] ?? 0) + row.quantity;
    drugTotal += row.quantity;
  }

  final todayDate = end;
  final horizon = todayDate.add(Duration(days: expiryWarningDays));
  final lowStock = <SupplyNote>[];
  final nearExpiry = <SupplyNote>[];
  for (final item in stock) {
    if (!siteOk(item.site)) continue;
    final expiry = item.expiryDate == null ? null : DateTime.tryParse(item.expiryDate!);
    final expired = expiry != null && DateTime(expiry.year, expiry.month, expiry.day).isBefore(todayDate);
    final soon = expiry != null && !DateTime(expiry.year, expiry.month, expiry.day).isAfter(horizon);
    if (item.available <= lowStockThreshold) {
      lowStock.add(SupplyNote(
        drugName: item.drugName,
        site: item.site ?? '',
        available: item.available,
        expiry: item.expiryDate,
        expired: expired,
      ));
    }
    if (soon) {
      nearExpiry.add(SupplyNote(
        drugName: item.drugName,
        site: item.site ?? '',
        available: item.available,
        expiry: item.expiryDate,
        expired: expired,
      ));
    }
  }

  final chosenReferrals = referrals.where((row) {
    final when = row.createdAt == null ? null : localDate(row.createdAt!);
    if (!inWindow(when)) return false;
    final visit = row.visitId == null ? null : _visit(visits, row.visitId!);
    if (visit == null) return site == 'All';
    return visitOk(visit);
  }).toList();
  final byStatus = <String, int>{};
  final byUrgency = <String, int>{};
  for (final row in chosenReferrals) {
    byStatus[row.status] = (byStatus[row.status] ?? 0) + 1;
    final visit = row.visitId == null ? null : _visit(visits, row.visitId!);
    final urgency = visit?.triageColor ?? 'unknown';
    byUrgency[urgency] = (byUrgency[urgency] ?? 0) + 1;
  }

  final money = financialRecords.where((row) {
    if (!inWindow(row.recordDate)) return false;
    if (!siteOk(row.site) && (row.site ?? '').isNotEmpty) return false;
    if (orgFilter != null && row.organizationId != orgFilter) return false;
    return true;
  }).toList();
  final finance = summarizeFinances(allocated: allocatedBudget, currency: currency, records: money);
  final spendBySite = <String, double>{};
  for (final row in money.where((row) => row.isExpense && row.currency == currency)) {
    final key = (row.site == null || row.site!.isEmpty) ? 'Unassigned' : row.site!;
    spendBySite[key] = (spendBySite[key] ?? 0) + row.amount;
  }

  final siteNames = <String>{
    for (final visit in chosenVisits) visit.site,
    for (final row in chosenReferrals)
      if (_visit(visits, row.visitId ?? '') != null) _visit(visits, row.visitId!)!.site,
  };
  final comparisons = <SiteComparisonRow>[];
  for (final name in siteNames) {
    final atSite = chosenVisits.where((visit) => visit.site == name).toList();
    final ids = atSite.map((visit) => visit.id).toSet();
    comparisons.add(SiteComparisonRow(
      site: name,
      patients: atSite.map((visit) => visit.patientId).toSet().length,
      red: atSite.where((visit) => visit.triageColor == 'red').length,
      sam: nutrition.where((row) => row.visitId != null && ids.contains(row.visitId) && row.status == 'SAM').length,
      referrals: chosenReferrals.where((row) => _visit(visits, row.visitId ?? '')?.site == name).length,
    ));
  }
  comparisons.sort((a, b) => b.patients.compareTo(a.patients));

  final seen = patientIds.length;
  return DonorAnalytics(
    patients: seen,
    childrenUnderFive: chosenPatients.where((patient) => patient.isUnderFive).length,
    diagnoses: diagnoses,
    ageBands: ageBands,
    gender: gender,
    triage: triage,
    sites: comparisons,
    sam: sam,
    mam: mam,
    rutfEnrollment: rutf,
    highRisk: highRisk,
    drugs: drugs,
    drugsDispensed: drugTotal,
    lowStock: lowStock,
    nearExpiry: nearExpiry,
    referralsByStatus: byStatus,
    referralsByUrgency: byUrgency,
    referrals: chosenReferrals.length,
    finance: finance,
    spendBySite: spendBySite,
    costPerPatient: !finance.hasData || seen == 0 ? null : finance.spent / seen,
  );
}

DateTime? _rangeStart(DateTime today, DonorRange range) {
  final day = DateTime(today.year, today.month, today.day);
  return switch (range) {
    DonorRange.today => day,
    DonorRange.week => day.subtract(const Duration(days: 6)),
    DonorRange.month => day.subtract(const Duration(days: 29)),
    DonorRange.all => null,
  };
}

Patient? _patient(List<Patient> patients, String id) {
  for (final patient in patients) {
    if (patient.id == id) return patient;
  }
  return null;
}

VisitRec? _visit(List<VisitRec> visits, String id) {
  for (final visit in visits) {
    if (visit.id == id) return visit;
  }
  return null;
}

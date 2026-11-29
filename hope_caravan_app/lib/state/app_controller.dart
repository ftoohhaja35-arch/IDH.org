import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../algorithms/outbreak_detector.dart';
import '../algorithms/pharmacy_forecast.dart';
import '../algorithms/triage_algorithm.dart';
import '../clinical/catalog.dart';
import '../data/format.dart';
import '../data/repository.dart';
import '../models/records.dart';
import '../services/pdf_report.dart';
import '../services/session_store.dart';
import '../services/sync_service.dart';

class AppController extends ChangeNotifier {
  AppController({
    required this.repo,
    SessionStore? sessionStore,
    SyncService? syncService,
  })  : sessionStore = sessionStore ?? SessionStore(),
        syncService = syncService ?? SyncService();

  final HopeRepository repo;
  final SessionStore sessionStore;
  final SyncService syncService;

  /// Fires only when login, logout or language changes, so the app shell can
  /// rebuild direction without throwing away the screen on every data edit.
  final ValueNotifier<int> chrome = ValueNotifier<int>(0);

  bool ready = false;
  bool busy = false;
  AppUser? user;
  String workingSite = 'Tawila';
  bool arabic = true;
  String section = 'dashboard';
  String? openVisitId;
  CaravanSnapshot? snapshot;
  String? bannerEn;
  String? bannerAr;
  Uint8List? logoBytes;
  DateTime? lastSyncAt;
  String syncState = 'idle';
  Future<void> _syncTail = Future<void>.value();

  Future<void> get syncIdle => _syncTail;
  String get supabaseUrl => syncService.url;
  String get supabaseAnonKey => syncService.anonKey;
  bool get supabaseConfigured => syncService.configured;
  bool get supabaseUsingOverride => syncService.usingOverride;

  String tr(String en, String ar) => arabic ? ar : en;
  String get today => localDate(DateTime.now());
  bool get canSwitchSite => user?.role == 'Admin' || user?.role == 'Viewer';
  bool can(String area) => roleCan(user?.role, area);

  Future<void> bootstrap() async {
    try {
      await syncService.restoreSettings();
    } catch (_) {
      // Keep the compiled project if the phone cannot read saved settings.
    }
    lastSyncAt = parseTimestamp(await repo.meta('last_sync_at'));
    arabic = await sessionStore.readArabic();
    final saved = await sessionStore.read();
    if (saved != null) {
      final restored = await repo.userById(saved.userId);
      if (restored != null) {
        user = restored;
        workingSite = saved.site;
        arabic = saved.arabic;
      }
    }
    await reload();
    try {
      final data = await rootBundle.load('assets/images/hope-logo.png');
      logoBytes = data.buffer.asUint8List();
    } catch (_) {
      logoBytes = null;
    }
    ready = true;
    notifyListeners();
    chrome.value++;
    if (user != null) _scheduleSync();
  }

  Future<void> reload() async {
    snapshot = await repo.load();
    notifyListeners();
  }

  Future<bool> login({
    required String site,
    required String role,
    required String password,
  }) async {
    busy = true;
    notifyListeners();
    final found = await repo.login(site: site, role: role, password: password);
    busy = false;
    if (found == null) {
      bannerEn = 'Wrong password for that site and role.';
      bannerAr = 'كلمة السر غير صحيحة لهذا الموقع والدور.';
      notifyListeners();
      return false;
    }
    user = found;
    workingSite = site;
    section = 'dashboard';
    openVisitId = null;
    bannerEn = null;
    bannerAr = null;
    await sessionStore.write(SessionData(
      userId: found.id,
      site: site,
      arabic: arabic,
      loginAt: DateTime.now(),
    ));
    await reload();
    chrome.value++;
    _scheduleSync();
    return true;
  }

  Future<void> logout() async {
    user = null;
    openVisitId = null;
    section = 'dashboard';
    await sessionStore.clear();
    notifyListeners();
    chrome.value++;
  }

  Future<void> toggleLanguage() async {
    arabic = !arabic;
    await sessionStore.writeArabic(arabic);
    final current = user;
    if (current != null) {
      await sessionStore.write(SessionData(
        userId: current.id,
        site: workingSite,
        arabic: arabic,
        loginAt: DateTime.now(),
      ));
    }
    notifyListeners();
    chrome.value++;
  }

  void setSite(String site) {
    if (!canSwitchSite && site != user?.site) return;
    workingSite = site;
    openVisitId = null;
    notifyListeners();
  }

  void openSection(String id) {
    if (id != 'dashboard' && !can(id)) {
      section = 'dashboard';
    } else {
      section = id;
    }
    openVisitId = null;
    notifyListeners();
  }

  void openVisit(String? id) {
    openVisitId = id;
    section = 'clinic';
    notifyListeners();
  }

  List<Patient> get patients => snapshot?.patients ?? const [];
  List<VisitRec> get visits => snapshot?.visits ?? const [];
  List<LabResult> get labs => snapshot?.labs ?? const [];
  List<StockItem> get stock => snapshot?.stock ?? const [];
  List<DispenseRec> get dispenses => snapshot?.dispenses ?? const [];
  List<NutritionRec> get nutrition => snapshot?.nutrition ?? const [];
  List<ReferralRec> get referrals => snapshot?.referrals ?? const [];

  bool get allSites => workingSite == 'All';

  List<VisitRec> get scopedVisits => allSites ? visits : visits.where((v) => v.site == workingSite).toList();

  List<Patient> get scopedPatients => allSites ? patients : patients.where((p) => p.location == workingSite).toList();

  Patient? patientById(String id) {
    for (final patient in patients) {
      if (patient.id == id) return patient;
    }
    return null;
  }

  VisitRec? visitById(String id) {
    for (final visit in visits) {
      if (visit.id == id) return visit;
    }
    return null;
  }

  List<LabResult> labsFor(String visitId) => labs.where((row) => row.visitId == visitId).toList();

  List<VisitRec> visitsForPatient(String patientId) {
    final rows = visits.where((v) => v.patientId == patientId).toList();
    rows.sort((a, b) => b.visitDate.compareTo(a.visitDate));
    return rows;
  }

  TriageResult triageFor(VisitRec visit) {
    final patient = patientById(visit.patientId);
    return evaluateTriage(VitalsInput(
      temperatureC: visit.temperature,
      bloodPressure: visit.bloodPressure,
      muacCm: visit.muac,
      ageYears: patient?.age,
      dangerSigns: visit.dangerSigns,
    ));
  }

  List<VisitRec> get doctorQueue {
    final active = scopedVisits.where((visit) {
      if (labsFor(visit.id).any((lab) => !lab.acknowledged)) return true;
      return visit.visitDate == today && visit.status == 'waiting';
    }).toList();
    return sortByTriage<VisitRec>(
      active,
      triage: triageFor,
      arrived: (visit) => visit.createdAt ?? DateTime.now(),
    );
  }

  int get todayPatients => scopedVisits.where((v) => v.visitDate == today).map((v) => v.patientId).toSet().length;

  int get todayChildren {
    final ids = scopedVisits.where((v) => v.visitDate == today).map((v) => v.patientId).toSet();
    return ids.where((id) => patientById(id)?.isUnderFive ?? false).length;
  }

  int get todayDrugs {
    var total = 0;
    for (final row in dispenses) {
      final when = row.dispensedAt;
      if (when == null || localDate(when) != today) continue;
      final item = _stockById(row.drugId);
      if (!allSites && item?.site != workingSite) continue;
      total += row.quantity;
    }
    return total;
  }

  int get todayReferrals {
    return _scopedReferrals.where((row) {
      final when = row.createdAt;
      return when != null && localDate(when) == today;
    }).length;
  }

  List<ReferralRec> get _scopedReferrals {
    if (allSites) return referrals;
    return referrals.where((row) {
      final visit = row.visitId == null ? null : visitById(row.visitId!);
      return visit?.site == workingSite;
    }).toList();
  }

  List<ReferralRec> get openReferrals {
    final rows = _scopedReferrals.where((row) => row.status != 'Completed').toList();
    rows.sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
    return rows;
  }

  List<VisitRec> get criticalToday => doctorQueue.where((v) => triageFor(v).level == TriageLevel.red).toList();

  List<OutbreakAlert> outbreakAlerts() {
    final grouped = <String, int>{};
    for (final visit in visits) {
      final keyName = (visit.icd10Code == null || visit.icd10Code!.isEmpty)
          ? (visit.diagnosis ?? '')
          : (diagnosisByIcd(visit.icd10Code)?.en ?? visit.diagnosis ?? visit.icd10Code!);
      if (keyName.isEmpty) continue;
      final day = DateTime.tryParse(visit.visitDate);
      if (day == null) continue;
      final bucket = '${visit.site}||$keyName||${localDate(day)}';
      grouped[bucket] = (grouped[bucket] ?? 0) + 1;
    }
    final series = <DailyDiagnosisCount>[];
    grouped.forEach((bucket, count) {
      final parts = bucket.split('||');
      series.add(DailyDiagnosisCount(
        site: parts[0],
        diagnosisKey: parts[1],
        day: DateTime.parse(parts[2]),
        count: count,
      ));
    });
    final alerts = detectOutbreaks(series);
    if (allSites) return alerts;
    return alerts.where((alert) => alert.site == workingSite).toList();
  }

  List<StockForecast> stockForecasts() {
    final inputs = <StockInput>[];
    for (final item in stock) {
      if (!allSites && item.site != workingSite) continue;
      final samples = dispenses
          .where((row) => row.drugId == item.id && row.dispensedAt != null)
          .map((row) => DispenseSample(at: row.dispensedAt!, quantity: row.quantity))
          .toList();
      inputs.add(StockInput(
        id: item.id,
        drugName: item.drugName,
        site: item.site ?? '',
        available: item.available,
        minLevel: item.minLevel,
        expiry: item.expiryDate == null ? null : DateTime.tryParse(item.expiryDate!),
        dispenses: samples,
      ));
    }
    return forecastStock(inputs);
  }

  List<StockForecast> get stockAlerts => stockForecasts().where((row) => row.needsAttention).toList();

  List<({VisitRec visit, RxLine line})> get pendingDispenses {
    final rows = <({VisitRec visit, RxLine line})>[];
    for (final visit in scopedVisits) {
      for (final line in visit.prescriptions) {
        if (!line.dispensed && line.quantity > 0) {
          rows.add((visit: visit, line: line));
        }
      }
    }
    return rows;
  }

  List<({VisitRec visit, LabReq request})> get pendingLabs {
    final rows = <({VisitRec visit, LabReq request})>[];
    for (final visit in scopedVisits) {
      for (final request in visit.labRequests) {
        if (request.status != 'done') rows.add((visit: visit, request: request));
      }
    }
    return rows;
  }

  List<Patient> search(String query) {
    final raw = query.trim().toLowerCase();
    if (raw.isEmpty) return scopedPatients;
    var needle = raw;
    if (raw.startsWith('hcs|')) {
      final parts = raw.split('|');
      if (parts.length >= 2) needle = parts[1];
    }
    return scopedPatients.where((patient) {
      return patient.fullName.toLowerCase().contains(raw) ||
          patient.fullNameEn.toLowerCase().contains(raw) ||
          patient.id.toLowerCase().contains(needle) ||
          patient.qrCode.toLowerCase().contains(raw) ||
          (patient.phone ?? '').contains(raw);
    }).toList();
  }

  StockItem? _stockById(String? id) {
    if (id == null) return null;
    for (final item in stock) {
      if (item.id == id) return item;
    }
    return null;
  }

  Future<Patient?> register(Map<String, Object?> form) async {
    try {
      final created = await repo.registerPatient(
        fullName: '${form['nameAr'] ?? ''}',
        fullNameEn: '${form['nameEn'] ?? ''}',
        gender: '${form['gender']}',
        site: '${form['site'] ?? workingSite}',
        age: asInt(form['age']),
        ageMonths: asInt(form['ageMonths']),
        phone: form['phone'] as String?,
        camp: form['camp'] as String?,
        photoUrl: form['photo'] as String?,
        createdBy: user?.id,
        temperature: asDouble(form['temperature']),
        bloodPressure: form['bloodPressure'] as String?,
        weight: asDouble(form['weight']),
        height: asDouble(form['height']),
        muac: asDouble(form['muac']),
        symptoms: (form['symptoms'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        dangerSigns: (form['danger'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      );
      await reload();
      _setBanner('Patient ${created.patient.id} registered.', 'تم تسجيل المريض ${created.patient.id}.');
      _scheduleSync();
      return created.patient;
    } on HopeFailure catch (error) {
      _setBanner('Could not register (${error.code}).', 'تعذر التسجيل (${error.code}).');
      return null;
    }
  }

  Future<bool> saveConsultation(Map<String, Object?> form) async {
    try {
      await repo.saveConsultation(
        visitId: '${form['visitId']}',
        doctorId: user?.id ?? '',
        icd10: form['icd10'] as String?,
        diagnosis: form['diagnosis'] as String?,
        treatment: form['treatment'] as String?,
        notes: form['notes'] as String?,
        symptoms: (form['symptoms'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        dangerSigns: (form['danger'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        prescriptions: (form['lines'] as List?)?.whereType<RxLine>().toList() ?? const [],
        labTests: (form['labs'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        refer: form['refer'] == true,
        hospital: '${form['hospital'] ?? ''}',
        reason: '${form['reason'] ?? ''}',
        temperature: asDouble(form['temperature']),
        bloodPressure: form['bloodPressure'] as String?,
        weight: asDouble(form['weight']),
        height: asDouble(form['height']),
        muac: asDouble(form['muac']),
      );
      await reload();
      _setBanner('Sent to pharmacy and laboratory.', 'تم الإرسال إلى الصيدلية والمختبر.');
      _scheduleSync();
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not save (${error.code}).', 'تعذر الحفظ (${error.code}).');
      return false;
    }
  }

  Future<String?> dispense(String visitId, String drugId) async {
    final code = await repo.dispense(visitId: visitId, drugId: drugId, dispensedBy: user?.id ?? '');
    await reload();
    if (code == null) {
      _setBanner('Dispensed and stock updated.', 'تم الصرف وخصم المخزون.');
      _scheduleSync();
    }
    return code;
  }

  Future<bool> saveLab({
    required String visitId,
    required String testType,
    required String result,
    required String unit,
  }) async {
    try {
      await repo.saveLabResult(
        visitId: visitId,
        testType: testType,
        result: result,
        unit: unit,
        labTech: user?.id ?? '',
      );
      await reload();
      _setBanner('Result saved. The doctor is notified.', 'حُفظت النتيجة ونُبّه الطبيب.');
      _scheduleSync();
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not save the result (${error.code}).', 'تعذر حفظ النتيجة (${error.code}).');
      return false;
    }
  }

  Future<void> acknowledge(String visitId) async {
    await repo.acknowledgeVisitLabs(visitId);
    await reload();
    _scheduleSync();
  }

  Future<void> saveNutrition({
    required String visitId,
    double? muac,
    double? weight,
    double? height,
    bool oedema = false,
  }) async {
    await repo.recordNutrition(visitId: visitId, muac: muac, weight: weight, height: height, oedema: oedema);
    await reload();
    _setBanner('Nutrition assessment saved.', 'حُفظ تقييم التغذية.');
    _scheduleSync();
  }

  Future<void> setReferral(String id, String status) async {
    await repo.setReferralStatus(id, status);
    await reload();
    _scheduleSync();
  }

  Future<SyncReport> syncNow() {
    final run = _syncTail.then((_) => _runSync(manual: true));
    _syncTail = _ignore(run);
    return run;
  }

  Future<String?> saveSupabaseSettings({required String url, required String anonKey}) async {
    final trimmedUrl = url.trim();
    final trimmedKey = anonKey.trim();
    if (trimmedUrl.isEmpty && trimmedKey.isEmpty) {
      await resetSupabaseSettings();
      return null;
    }
    final problem = syncService.validateSettings(trimmedUrl, trimmedKey);
    if (problem != null) return problem;
    await syncService.saveSettings(url: trimmedUrl, anonKey: trimmedKey);
    notifyListeners();
    return null;
  }

  Future<void> resetSupabaseSettings() async {
    await syncService.resetSettings();
    notifyListeners();
  }

  void _scheduleSync() {
    final run = _syncTail.then((_) => _runSync(manual: false));
    _syncTail = _ignore(run);
  }

  Future<void> _ignore(Future<SyncReport> run) async {
    try {
      await run;
    } catch (_) {
      // _runSync already records the failure. This only keeps the chain alive.
    }
  }

  Future<SyncReport> _runSync({required bool manual}) async {
    if (manual) {
      busy = true;
      notifyListeners();
    }
    try {
      final report = await syncService.synchronize(repo);
      if (report.finishedAt != null) lastSyncAt = report.finishedAt;
      syncState = !report.configured
          ? 'unconfigured'
          : report.offline
              ? 'offline'
              : report.failed > 0
                  ? 'error'
                  : 'ok';
      final show = manual || report.pushed > 0 || report.pulled > 0 || report.failed > 0;
      if (show) {
        bannerEn = report.messageEn;
        bannerAr = report.messageAr;
      }
      await reload();
      return report;
    } catch (error) {
      syncState = 'error';
      if (manual) {
        bannerEn = 'Sync stopped.';
        bannerAr = 'توقفت المزامنة.';
      }
      return SyncReport(
        configured: syncService.configured,
        pushed: 0,
        failed: 1,
        pulled: 0,
        skipped: 0,
        offline: false,
        reachedServer: false,
        messageEn: 'Sync stopped.',
        messageAr: 'توقفت المزامنة.',
        rawError: error.toString(),
      );
    } finally {
      if (manual) busy = false;
      notifyListeners();
    }
  }

  DonorReportData reportData({required int days}) {
    final end = DateTime.now();
    final start = DateTime(end.year, end.month, end.day).subtract(Duration(days: days - 1));
    bool inRange(String? day) {
      if (day == null || day.length < 10) return false;
      final parsed = DateTime.tryParse(day.substring(0, 10));
      if (parsed == null) return false;
      final date = DateTime(parsed.year, parsed.month, parsed.day);
      final from = DateTime(start.year, start.month, start.day);
      final to = DateTime(end.year, end.month, end.day);
      return !date.isBefore(from) && !date.isAfter(to);
    }

    final periodVisits = scopedVisits.where((v) => inRange(v.visitDate)).toList();
    final patientIds = periodVisits.map((v) => v.patientId).toSet();
    final diagnoses = <String, int>{};
    for (final visit in periodVisits) {
      final label = diagnosisByIcd(visit.icd10Code)?.en ?? visit.diagnosis;
      if (label == null || label.isEmpty) continue;
      final key = visit.icd10Code == null || visit.icd10Code!.isEmpty ? label : '${visit.icd10Code} $label';
      diagnoses[key] = (diagnoses[key] ?? 0) + 1;
    }
    final drugs = <String, int>{};
    var drugTotal = 0;
    for (final row in dispenses) {
      final when = row.dispensedAt;
      if (when == null || !inRange(localDate(when))) continue;
      final item = _stockById(row.drugId);
      if (!allSites && item?.site != workingSite) continue;
      final name = item?.drugName ?? row.drugId ?? 'Medicine';
      drugs[name] = (drugs[name] ?? 0) + row.quantity;
      drugTotal += row.quantity;
    }
    final nutritionRows = nutrition.where((row) {
      final visit = row.visitId == null ? null : visitById(row.visitId!);
      return visit != null && (allSites || visit.site == workingSite) && inRange(visit.visitDate);
    });
    return DonorReportData(
      site: allSites ? 'All Darfur sites' : workingSite,
      from: start,
      to: end,
      patients: patientIds.length,
      childrenUnderFive: patientIds.where((id) => patientById(id)?.isUnderFive ?? false).length,
      drugsDispensed: drugTotal,
      referrals: _scopedReferrals.where((row) => inRange(row.createdAt == null ? null : localDate(row.createdAt!))).length,
      sam: nutritionRows.where((row) => row.status == 'SAM').length,
      mam: nutritionRows.where((row) => row.status == 'MAM').length,
      diagnoses: diagnoses,
      drugs: drugs,
      generatedAt: DateTime.now(),
    );
  }

  void clearBanner() {
    bannerEn = null;
    bannerAr = null;
    notifyListeners();
  }

  void _setBanner(String en, String ar) {
    bannerEn = en;
    bannerAr = ar;
    notifyListeners();
  }
}

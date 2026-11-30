import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../algorithms/outbreak_detector.dart';
import '../algorithms/pharmacy_forecast.dart';
import '../algorithms/triage_algorithm.dart';
import '../clinical/catalog.dart';
import '../clinical/lab_workflow.dart';
import '../data/format.dart';
import '../data/repository.dart';
import '../models/medical.dart';
import '../models/records.dart';
import '../models/settings.dart';
import '../services/pdf_report.dart';
import '../theme/hope_theme.dart';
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
  ThemeMode themeMode = ThemeMode.system;
  String section = 'dashboard';
  int settingsInitialTab = 0;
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
  bool get canSwitchSite => user?.role == 'Admin' || user?.role == 'Viewer' || user?.role == 'MedicalDirector';

  bool can(String area) {
    if (!shellAllows(user?.role, area)) return false;
    return settings.moduleEnabled(area);
  }

  bool get isViewer => user?.role == 'Viewer';

  bool get canManageLab => roleCanManageLab(user?.role) && settings.moduleEnabled('lab');

  bool get canManagePatients => roleCanManagePatients(user?.role);

  /// Patients tab always opens the register, with a switch into the clinic queue.
  String get patientsTabSection => 'patients';

  /// Inventory tab: pharmacy when allowed, the lab bench for a lab technician,
  /// otherwise a read-only stock glance.
  String get inventoryTabSection {
    if (can('pharmacy')) return 'pharmacy';
    if (user?.role == 'Lab' && can('lab')) return 'lab';
    return 'inventory';
  }

  int get shellTab {
    if (section == 'dashboard') return 0;
    if (section == 'patients' || section == 'register' || section == 'clinic') return 1;
    if (section == inventoryTabSection) return 2;
    return 3;
  }

  void selectShellTab(int index) {
    switch (index) {
      case 0:
        openSection('dashboard');
      case 1:
        openSection(patientsTabSection);
      case 2:
        openSection(inventoryTabSection);
      default:
        openSection('more');
    }
  }

  bool _blockViewer() {
    if (!isViewer) return false;
    _setBanner('This account is read only.', 'هذا الحساب للعرض فقط.');
    return true;
  }

  Future<void> bootstrap() async {
    try {
      await syncService.restoreSettings();
    } catch (_) {
      // Keep the compiled project if the phone cannot read saved settings.
    }
    lastSyncAt = parseTimestamp(await repo.meta('last_sync_at'));
    arabic = await sessionStore.readArabic();
    themeMode = await sessionStore.readThemeMode();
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
    _keepWorkingSiteValid();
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
    _keepWorkingSiteValid();
    notifyListeners();
  }

  void _keepWorkingSiteValid() {
    if (workingSite == 'All') return;
    final enabled = operationalSites.map((site) => site.id).toSet();
    if (enabled.isEmpty || enabled.contains(workingSite)) return;
    workingSite = operationalSites.first.id;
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

  /// Ends the signed-in session only. The SQLite register, sync queue and
  /// backup files stay on the device.
  Future<void> logout() async {
    user = null;
    openVisitId = null;
    section = 'dashboard';
    await sessionStore.clear();
    notifyListeners();
    chrome.value++;
  }

  /// Light, dark, or the phone's system setting. Stored outside the session
  /// so a sign-out or an app update does not reset it.
  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    await sessionStore.writeThemeMode(mode);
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

  void openSettings({int tab = 0}) {
    settingsInitialTab = tab;
    openSection('settings');
  }

  void openSection(String id) {
    const shellTabs = {'dashboard', 'more', 'patients', 'inventory'};
    if (!shellTabs.contains(id) && id != 'dashboard' && !can(id)) {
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

  SystemSettings get settings => snapshot?.settings ?? SystemSettings.defaults();
  List<Organization> get organizations => snapshot?.organizations ?? const [];
  List<FinancialRecord> get financialRecords => snapshot?.financialRecords ?? const [];
  List<MedicalDirective> get directives => snapshot?.directives ?? const [];
  List<MedicalReport> get medicalReports => snapshot?.medicalReports ?? const [];

  List<MedicalDirective> directivesForCurrentUser() {
    final current = user;
    if (current == null) return const [];
    final rows = directives.where((row) {
      return directiveVisibleTo(role: current.role, site: current.site, directive: row);
    }).toList();
    rows.sort((a, b) {
      final rank = _priorityRank(b.priority).compareTo(_priorityRank(a.priority));
      if (rank != 0) return rank;
      return (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000));
    });
    return rows;
  }

  int get openDirectiveCount => directivesForCurrentUser().where((row) => row.status == 'Open').length;

  List<OperationalSite> get operationalSites {
    final enabled = settings.enabledSites;
    return enabled.isEmpty ? defaultDarfurSites() : enabled;
  }

  Organization get brandingOrganization => resolveBranding(
        organizations: organizations,
        deviceOrganizationId: settings.activeOrganizationId,
        userOrganizationId: user?.organizationId,
        adminUsesDevice: user?.role == 'Admin',
      );

  String get brandName => brandingOrganization.name(arabic);
  Color get brandPrimary => colorFromHex(brandingOrganization.primaryColor);
  Color get brandSecondary => colorFromHex(brandingOrganization.secondaryColor, fallback: HopeColors.green);

  /// Custom partner logo. Null means the bundled HOPE mark.
  Uint8List? get customLogoBytes => decodeLogoData(brandingOrganization.logoData);

  Uint8List? get reportLogoBytes => customLogoBytes ?? logoBytes;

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
    final alerts = detectOutbreaks(series, caseThreshold: settings.epidemicAlertThreshold);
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
        minLevel: settings.lowStockThreshold,
        expiry: item.expiryDate == null ? null : DateTime.tryParse(item.expiryDate!),
        dispenses: samples,
      ));
    }
    return forecastStock(inputs, expiryHorizonDays: settings.expiryWarningDays);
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
    return labWorklist.where((row) => row.request.status != 'done').toList();
  }

  List<({VisitRec visit, LabReq request})> get labWorklist {
    final rows = <({VisitRec visit, LabReq request})>[];
    for (final visit in scopedVisits) {
      for (final request in visit.labRequests) {
        if (request.testType.isEmpty) continue;
        rows.add((visit: visit, request: request));
      }
    }
    int rank(String? color) => switch (color) {
          'red' => 0,
          'yellow' => 1,
          _ => 2,
        };
    rows.sort((a, b) {
      final byColor = rank(a.visit.triageColor).compareTo(rank(b.visit.triageColor));
      if (byColor != 0) return byColor;
      return b.visit.visitDate.compareTo(a.visit.visitDate);
    });
    return rows;
  }

  int labCount(String bucket) {
    return labWorklist.where((row) => labBucket(row.request.status) == bucket).length;
  }

  String personName(String? id) {
    if (id == null || id.isEmpty) return tr('Walk-in', 'حضور مباشر');
    for (final account in snapshot?.users ?? const <AppUser>[]) {
      if (account.id == id) return account.displayName(arabic);
    }
    return id;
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
    if (_blockViewer()) return null;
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
        notes: composeVisitNotes(
          null,
          heartRate: asInt(form['heartRate']),
          spo2: asInt(form['spo2']),
        ),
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

  String clinicalNotesFor(String patientId) {
    final rows = visits.where((visit) => visit.patientId == patientId).toList()
      ..sort((a, b) => (b.updatedAt ?? DateTime(2000)).compareTo(a.updatedAt ?? DateTime(2000)));
    if (rows.isEmpty) return '';
    return splitVitals(rows.first.notes).notes;
  }

  Future<bool> updatePatient(Map<String, Object?> form) async {
    if (!canManagePatients) {
      _setBanner('This role cannot edit patients.', 'هذا الدور لا يعدّل المرضى.');
      return false;
    }
    try {
      await repo.updatePatient(
        id: '${form['id']}',
        fullName: '${form['nameAr'] ?? ''}',
        fullNameEn: '${form['nameEn'] ?? ''}',
        gender: '${form['gender']}',
        site: '${form['site'] ?? workingSite}',
        age: asInt(form['age']),
        ageMonths: asInt(form['ageMonths']),
        phone: form['phone'] as String?,
        photoUrl: form['photo'] as String?,
        notes: form['notes'] as String?,
      );
      await reload();
      _setBanner('Patient updated.', 'تم تحديث بيانات المريض.');
      _scheduleSync();
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not update the patient (${error.code}).', 'تعذر تحديث المريض (${error.code}).');
      return false;
    }
  }

  Future<bool> deletePatient(String id) async {
    if (!canManagePatients) {
      _setBanner('This role cannot delete patients.', 'هذا الدور لا يحذف المرضى.');
      return false;
    }
    try {
      if (openVisitId != null && visitById(openVisitId!)?.patientId == id) {
        openVisitId = null;
      }
      await repo.deletePatient(id);
      await reload();
      _setBanner('Patient removed.', 'تم حذف المريض.');
      _scheduleSync();
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not delete the patient (${error.code}).', 'تعذر حذف المريض (${error.code}).');
      return false;
    }
  }

  Future<bool> saveConsultation(Map<String, Object?> form) async {
    if (_blockViewer()) return false;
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
    if (_blockViewer()) return 'read_only';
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
    String flag = kFlagNormal,
    String? notes,
  }) async {
    if (_blockViewer()) return false;
    if (!canManageLab) {
      _setBanner('This role cannot record lab results.', 'هذا الدور لا يسجل نتائج المختبر.');
      return false;
    }
    try {
      var chosen = flag;
      final alert = testType == 'Hemoglobin' ? hemoglobinAlert(result) : null;
      if (alert != null && labFlagRank(alert.flag) > labFlagRank(chosen)) {
        chosen = alert.flag;
      }
      final encoded = encodeLabNote(chosen, notes ?? '');
      await repo.saveLabResult(
        visitId: visitId,
        testType: testType,
        result: result,
        unit: unit,
        labTech: user?.id ?? '',
        notes: encoded.isEmpty ? null : encoded,
      );
      await reload();
      if (alert != null) {
        _setBanner(alert.messageEn, alert.messageAr);
      } else {
        _setBanner('Result saved. The doctor is notified.', 'حُفظت النتيجة ونُبّه الطبيب.');
      }
      _scheduleSync();
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not save the result (${error.code}).', 'تعذر حفظ النتيجة (${error.code}).');
      return false;
    }
  }

  Future<bool> startLab({required String visitId, required String testType}) async {
    if (_blockViewer()) return false;
    if (!canManageLab) {
      _setBanner('This role cannot record lab results.', 'هذا الدور لا يسجل نتائج المختبر.');
      return false;
    }
    try {
      await repo.setLabRequestStatus(visitId: visitId, testType: testType, status: kLabInProgress);
      await reload();
      _setBanner('Test started.', 'بدأ الفحص.');
      _scheduleSync();
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not start the test (${error.code}).', 'تعذر بدء الفحص (${error.code}).');
      return false;
    }
  }

  Future<bool> orderWalkInLab({required String patientId, required List<String> tests}) async {
    if (_blockViewer()) return false;
    if (!canManageLab) {
      _setBanner('This role cannot order lab tests.', 'هذا الدور لا يطلب فحوصات.');
      return false;
    }
    final patient = patientById(patientId);
    if (patient == null) return false;
    final site = !allSites ? workingSite : (patient.location ?? operationalSites.first.id);
    try {
      await repo.orderLabTests(
        patientId: patientId,
        site: site,
        tests: tests,
        note: 'Walk-in / rapid screening',
      );
      await reload();
      _setBanner('Lab order created.', 'تم إنشاء طلب المختبر.');
      _scheduleSync();
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not create the order (${error.code}).', 'تعذر إنشاء الطلب (${error.code}).');
      return false;
    }
  }

  Future<void> acknowledge(String visitId) async {
    if (_blockViewer()) return;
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
    if (_blockViewer()) return;
    await repo.recordNutrition(visitId: visitId, muac: muac, weight: weight, height: height, oedema: oedema);
    await reload();
    _setBanner('Nutrition assessment saved.', 'حُفظ تقييم التغذية.');
    _scheduleSync();
  }

  Future<void> setReferral(String id, String status) async {
    if (_blockViewer()) return;
    await repo.setReferralStatus(id, status);
    await reload();
    _scheduleSync();
  }

  Future<SyncReport> syncNow() {
    final run = _syncTail.then((_) => _runSync(manual: true));
    _syncTail = _ignore(run);
    return run;
  }

  /// Reloads SQLite (or Hive on the web) and, when the server answers, pushes
  /// and pulls. Offline, the local reload still stands.
  Future<RefreshOutcome> refreshNow() async {
    await reload();
    try {
      final report = await syncNow();
      final localOnly = report.offline || !report.configured || !report.reachedServer;
      if (localOnly) {
        return RefreshOutcome(
          synced: false,
          offline: true,
          pushed: report.pushed,
          pulled: report.pulled,
          messageEn: 'Offline. Local register refreshed.',
          messageAr: 'بدون اتصال. تم تحديث السجل المحلي.',
        );
      }
      final count = report.pushed + report.pulled;
      return RefreshOutcome(
        synced: true,
        offline: false,
        pushed: report.pushed,
        pulled: report.pulled,
        messageEn: 'Synced $count record(s).',
        messageAr: 'تمت مزامنة $count سجل.',
      );
    } catch (_) {
      return const RefreshOutcome(
        synced: false,
        offline: true,
        pushed: 0,
        pulled: 0,
        messageEn: 'Offline. Local register refreshed.',
        messageAr: 'بدون اتصال. تم تحديث السجل المحلي.',
      );
    }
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
    if (!settings.autoSyncOnWrite) return;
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
    final financeRows = financialRecords.where((row) {
      if (!allSites && row.site != null && row.site!.isNotEmpty && row.site != workingSite) return false;
      return inRange(row.recordDate);
    }).toList();
    final finance = summarizeFinances(
      allocated: settings.totalAllocatedBudget,
      currency: settings.currency,
      records: financeRows.isEmpty ? _scopedFinance() : financeRows,
    );
    final org = brandingOrganization;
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
      orgName: org.name(false),
      primaryHex: org.primaryColor,
      subtitle: org.subtitle(false) ?? 'Donor report — English',
      showHopeCobrand: org.showHopeCobrand,
      sitesCovered: operationalSites.map((site) => site.en).join(', '),
      financial: finance.hasData ? finance : null,
    );
  }

  List<FinancialRecord> _scopedFinance() {
    if (allSites) return financialRecords;
    return financialRecords.where((row) => row.site == null || row.site!.isEmpty || row.site == workingSite).toList();
  }

  String siteLabel(String id) {
    for (final site in settings.sites) {
      if (site.id == id) return site.label(arabic);
    }
    if (id == 'All') return tr('All sites', 'كل المواقع');
    return id;
  }

  List<String> campsFor(String siteId) {
    for (final site in settings.sites) {
      if (site.id == siteId && site.camps.isNotEmpty) return site.camps;
    }
    return siteById(siteId).camps;
  }

  List<String> get hospitalChoices {
    final names = <String>[
      for (final site in settings.sites)
        if (site.hospital.trim().isNotEmpty) site.hospital,
      ...kExtraHospitals,
    ];
    final seen = <String>{};
    return [for (final name in names) if (seen.add(name)) name];
  }

  Organization? organizationById(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final org in organizations) {
      if (org.id == id) return org;
    }
    return null;
  }

  Future<bool> saveSettings(SystemSettings next, {bool applyLanguage = false}) async {
    try {
      await repo.saveSettings(next);
      if (applyLanguage && (next.defaultLanguage == 'ar' || next.defaultLanguage == 'en')) {
        arabic = next.defaultLanguage == 'ar';
        await sessionStore.writeArabic(arabic);
      }
      await reload();
      chrome.value++;
      _scheduleSync();
      _setBanner('System settings saved.', 'حُفظت إعدادات النظام.');
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not save settings (${error.code}).', 'تعذر حفظ الإعدادات (${error.code}).');
      return false;
    }
  }

  Future<bool> setActiveOrganization(String id) async {
    if (organizationById(id) == null) return false;
    try {
      await repo.saveSettings(settings.copyWith(activeOrganizationId: id));
      await reload();
      chrome.value++;
      _scheduleSync();
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not switch organization (${error.code}).', 'تعذر تبديل المنظمة (${error.code}).');
      return false;
    }
  }

  Future<bool> deleteOrganization(String id) async {
    if (user?.role != 'Admin') {
      _setBanner('Only an admin can remove an organization.', 'حذف المنظمة للمدير فقط.');
      return false;
    }
    try {
      await repo.deleteOrganization(id);
      final current = user;
      if (current != null) user = await repo.userById(current.id);
      await reload();
      chrome.value++;
      _scheduleSync();
      _setBanner('Organization removed.', 'حُذفت المنظمة.');
      return true;
    } on HopeFailure catch (error) {
      final protected = error.code == 'protected';
      _setBanner(
        protected ? 'The built-in HOPE organization cannot be deleted.' : 'Could not delete the organization (${error.code}).',
        protected ? 'لا يمكن حذف منظمة الأمل المدمجة.' : 'تعذر حذف المنظمة (${error.code}).',
      );
      return false;
    }
  }

  Future<Map<String, Object?>> exportBackup() => repo.exportBackup();

  Future<int> mergeBackup(Map<String, Object?> backup) async {
    if (user?.role != 'Admin') {
      _setBanner('Only an admin can restore a backup.', 'استعادة النسخة للمدير فقط.');
      return 0;
    }
    try {
      final applied = await repo.mergeBackup(backup);
      await reload();
      chrome.value++;
      _scheduleSync();
      _setBanner('Backup merged. $applied record(s) updated.', 'دُمجت النسخة. تم تحديث $applied سجل.');
      return applied;
    } on HopeFailure catch (error) {
      _setBanner('Could not restore the backup (${error.code}).', 'تعذر استعادة النسخة (${error.code}).');
      return 0;
    }
  }

  Future<bool> saveOrganization(Organization org) async {
    try {
      await repo.saveOrganization(org);
      await reload();
      chrome.value++;
      _scheduleSync();
      _setBanner('Organization saved.', 'حُفظت المنظمة.');
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not save the organization (${error.code}).', 'تعذر حفظ المنظمة (${error.code}).');
      return false;
    }
  }

  Future<bool> saveFinancial(FinancialRecord record) async {
    if (_blockViewer()) return false;
    try {
      await repo.saveFinancial(record);
      await reload();
      _scheduleSync();
      _setBanner('Financial record saved.', 'حُفظ القيد المالي.');
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not save the record (${error.code}).', 'تعذر حفظ القيد (${error.code}).');
      return false;
    }
  }

  Future<bool> deleteFinancial(String id) async {
    if (_blockViewer()) return false;
    try {
      await repo.deleteFinancial(id);
      await reload();
      _scheduleSync();
      _setBanner('Financial record removed.', 'حُذف القيد المالي.');
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not remove the record (${error.code}).', 'تعذر حذف القيد (${error.code}).');
      return false;
    }
  }

  Future<bool> createUser(Map<String, Object?> form) async {
    try {
      await repo.createUser(
        fullName: '${form['nameAr'] ?? ''}',
        fullNameEn: '${form['nameEn'] ?? ''}',
        role: '${form['role']}',
        site: '${form['site']}',
        username: '${form['username']}',
        password: '${form['password']}',
        organizationId: form['organizationId'] as String?,
        active: form['active'] != false,
      );
      await reload();
      _scheduleSync();
      _setBanner('User created.', 'تم إنشاء المستخدم.');
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not create the user (${error.code}).', 'تعذر إنشاء المستخدم (${error.code}).');
      return false;
    }
  }

  Future<bool> updateUser({
    required String id,
    String? role,
    String? site,
    String? organizationId,
    bool? active,
    bool clearOrganization = false,
  }) async {
    try {
      await repo.updateUser(
        id: id,
        role: role,
        site: site,
        organizationId: organizationId,
        active: active,
        clearOrganization: clearOrganization,
      );
      if (user?.id == id) {
        user = await repo.userById(id);
      }
      await reload();
      chrome.value++;
      _scheduleSync();
      _setBanner('User updated.', 'تم تحديث المستخدم.');
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not update the user (${error.code}).', 'تعذر تحديث المستخدم (${error.code}).');
      return false;
    }
  }

  Future<bool> resetUserPassword({required String id, required String password}) async {
    try {
      await repo.resetUserPassword(id: id, password: password);
      await reload();
      _scheduleSync();
      _setBanner('Password reset on this device.', 'أُعيد تعيين كلمة السر على هذا الجهاز.');
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not reset the password (${error.code}).', 'تعذر إعادة تعيين كلمة السر (${error.code}).');
      return false;
    }
  }

  bool get canIssueDirectives => user?.role == 'Admin' || user?.role == 'MedicalDirector';

  Future<bool> saveDirective(MedicalDirective directive) async {
    try {
      await repo.saveDirective(directive);
      await reload();
      _scheduleSync();
      _setBanner('Directive sent.', 'أُرسل التوجيه.');
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not send the directive (${error.code}).', 'تعذر إرسال التوجيه (${error.code}).');
      return false;
    }
  }

  Future<bool> acknowledgeDirective({
    required String id,
    required String status,
    String? note,
  }) async {
    if (_blockViewer()) return false;
    try {
      await repo.updateDirectiveStatus(
        id: id,
        status: status,
        actorId: user?.id ?? '',
        note: note,
      );
      await reload();
      _scheduleSync();
      _setBanner('Directive updated.', 'تم تحديث التوجيه.');
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not update the directive (${error.code}).', 'تعذر تحديث التوجيه (${error.code}).');
      return false;
    }
  }

  Future<bool> saveMedicalReport(MedicalReport report) async {
    try {
      await repo.saveMedicalReport(report);
      await reload();
      _scheduleSync();
      _setBanner('Medical report saved.', 'حُفظ التقرير الطبي.');
      return true;
    } on HopeFailure catch (error) {
      _setBanner('Could not save the report (${error.code}).', 'تعذر حفظ التقرير (${error.code}).');
      return false;
    }
  }

  Future<bool> escalateReferral(ReferralRec referral) async {
    final visit = referral.visitId == null ? null : visitById(referral.visitId!);
    final site = visit?.site ?? workingSite;
    final patient = visit == null ? null : patientById(visit.patientId);
    final name = patient?.fullNameEn ?? referral.visitId ?? referral.id;
    final okStatus = referral.id;
    await setReferral(okStatus, 'Escalated');
    return saveDirective(MedicalDirective(
      id: '',
      title: 'Escalated referral',
      body: 'Urgent referral for $name at $site. ${referral.reason}',
      targetRole: 'Doctor',
      targetSite: site == 'All' ? 'All' : site,
      priority: 'Emergency',
      status: 'Open',
      authorId: user?.id,
      statusNote: null,
      acknowledgedBy: null,
      createdAt: null,
      updatedAt: null,
    ));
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

int _priorityRank(String priority) {
  return switch (priority) {
    'Emergency' => 3,
    'Urgent' => 2,
    _ => 1,
  };
}

class RefreshOutcome {
  const RefreshOutcome({
    required this.synced,
    required this.offline,
    required this.pushed,
    required this.pulled,
    required this.messageEn,
    required this.messageAr,
  });

  final bool synced;
  final bool offline;
  final int pushed;
  final int pulled;
  final String messageEn;
  final String messageAr;
}

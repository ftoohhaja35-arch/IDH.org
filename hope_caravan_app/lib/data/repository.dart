import 'dart:convert';

import '../algorithms/nutrition_algorithm.dart';
import '../algorithms/triage_algorithm.dart';
import '../clinical/catalog.dart';
import '../clinical/lab_workflow.dart';
import '../models/medical.dart';
import '../models/records.dart';
import '../models/settings.dart';
import '../security/password.dart';
import '../security/seed_accounts.dart';
import 'format.dart';
import 'hope_store.dart';
import 'seed_data.dart';
import 'sync_codec.dart';

const kHopeBackupFormat = 'hope-caravan-backup';
const kHopeBackupVersion = 1;

class HopeRepository {
  HopeRepository(this.store, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final HopeStore store;
  final DateTime Function() _now;

  Future<void> init() async {
    await store.init();
    final users = await store.all('users');
    final patients = await store.all('patients');
    // Demo rows are inserted only into a blank register. A database that
    // already has staff or patients — including one copied forward by an
    // update — is never reseeded or overwritten.
    if (users.isEmpty && patients.isEmpty) {
      await seedCaravan(store, now: _now());
    }
    await _ensureV12Defaults();
    await rotateRetiredSeedPasswords();
  }

  /// Moves seeded accounts that still use the retired training password onto
  /// their new hash and queues the row. Custom passwords are not touched.
  Future<int> rotateRetiredSeedPasswords() async {
    final rows = await store.all('users');
    var changed = 0;
    for (final row in rows) {
      final username = asString(row['username']) ?? '';
      final salt = asString(row['password_salt']) ?? '';
      final hash = asString(row['password_hash']) ?? '';
      final next = replacementForRetiredAccount(username: username, salt: salt, hash: hash);
      if (next == null) continue;
      final current = AppUser.fromMap(row);
      final updated = AppUser(
        id: current.id,
        fullName: current.fullName,
        fullNameEn: current.fullNameEn,
        role: current.role,
        site: current.site,
        username: current.username,
        passwordHash: next.hash,
        passwordSalt: next.salt,
        active: current.active,
        organizationId: current.organizationId,
      );
      await _save('users', updated.toMap());
      changed++;
    }
    return changed;
  }

  /// Inserts the HOPE organization and the default settings row when missing.
  /// Direct upserts, same as the clinical seed, so a first launch does not
  /// fill the sync queue with rows the server may not have tables for yet.
  Future<void> _ensureV12Defaults() async {
    final orgs = await store.all('organizations');
    if (orgs.isEmpty) {
      await store.upsert('organizations', Organization.hopeDefault(now: _now()).toMap());
    }
    final settings = await store.all('system_settings');
    if (settings.isEmpty) {
      await store.upsert('system_settings', SystemSettings.defaults(now: _now()).toMap());
    }
  }

  Future<CaravanSnapshot> load() async {
    final queue = await store.all('sync_queue');
    var waiting = 0;
    var stuck = 0;
    for (final row in queue) {
      if (isRetryableQueueRow(row['status'], row['retry_count'])) {
        waiting++;
      } else if (row['status'] == 'error') {
        stuck++;
      }
    }
    return CaravanSnapshot(
      patients: (await store.all('patients')).map(Patient.fromMap).toList(),
      visits: (await store.all('visits')).map(VisitRec.fromMap).toList(),
      labs: (await store.all('lab_results')).map(LabResult.fromMap).toList(),
      stock: (await store.all('pharmacy_stock')).map(StockItem.fromMap).toList(),
      dispenses: (await store.all('pharmacy_dispensing')).map(DispenseRec.fromMap).toList(),
      nutrition: (await store.all('nutrition')).map(NutritionRec.fromMap).toList(),
      referrals: (await store.all('referrals')).map(ReferralRec.fromMap).toList(),
      users: (await store.all('users')).map(AppUser.fromMap).toList(),
      organizations: (await store.all('organizations')).map(Organization.fromMap).toList(),
      settings: await _readSettings(),
      financialRecords: (await store.all('financial_records')).map(FinancialRecord.fromMap).toList(),
      directives: (await store.all('medical_directives')).map(MedicalDirective.fromMap).toList(),
      medicalReports: (await store.all('medical_reports')).map(MedicalReport.fromMap).toList(),
      pendingSync: waiting,
      stuckSync: stuck,
    );
  }

  Future<AppUser?> userById(String id) async {
    final rows = await store.all('users');
    for (final row in rows) {
      if (row['id'] == id) return AppUser.fromMap(row);
    }
    return null;
  }

  Future<AppUser?> login({
    required String site,
    required String role,
    required String password,
  }) async {
    final users = (await store.all('users')).map(AppUser.fromMap).where((user) {
      if (!user.active || user.role != role) return false;
      final siteOk = user.site == site || user.site == 'All';
      if (!siteOk) return false;
      return verifyPassword(password, user.passwordSalt, user.passwordHash);
    }).toList();
    if (users.isEmpty) return null;
    users.sort((a, b) => (a.site == site ? 0 : 1).compareTo(b.site == site ? 0 : 1));
    return users.first;
  }

  Future<({Patient patient, VisitRec visit})> registerPatient({
    required String fullName,
    required String fullNameEn,
    required String gender,
    required String site,
    int? age,
    int? ageMonths,
    String? phone,
    String? camp,
    String? photoUrl,
    String? createdBy,
    double? temperature,
    String? bloodPressure,
    double? weight,
    double? height,
    double? muac,
    List<String> symptoms = const [],
    List<String> dangerSigns = const [],
    String? notes,
  }) async {
    final name = fullName.trim();
    final nameEn = fullNameEn.trim().isEmpty ? name : fullNameEn.trim();
    if (name.length < 2 && nameEn.length < 2) {
      throw HopeFailure('name');
    }
    if (gender != 'Male' && gender != 'Female') {
      throw HopeFailure('gender');
    }
    if (age == null && ageMonths == null) {
      throw HopeFailure('age');
    }
    final years = age ?? ((ageMonths ?? 0) ~/ 12);
    final id = await _nextPatientId(site);
    final now = _now();
    final patient = Patient(
      id: id,
      qrCode: 'HCS|$id|${nameEn.replaceAll('|', '/')}|$site',
      fullName: name.isEmpty ? nameEn : name,
      fullNameEn: nameEn,
      age: years,
      ageMonths: ageMonths,
      gender: gender,
      phone: _blank(phone),
      location: site,
      campName: _blank(camp),
      photoUrl: _blank(photoUrl),
      createdAt: now,
      createdBy: createdBy,
      updatedAt: now,
    );
    await _save('patients', patient.toMap());
    final visit = await _makeVisit(
      patient: patient,
      site: site,
      when: now,
      temperature: temperature,
      bloodPressure: bloodPressure,
      weight: weight,
      height: height,
      muac: muac,
      symptoms: symptoms,
      dangerSigns: dangerSigns,
      status: 'waiting',
      notes: notes,
    );
    return (patient: patient, visit: visit);
  }

  Future<Patient> updatePatient({
    required String id,
    required String fullName,
    required String fullNameEn,
    required String gender,
    required String site,
    int? age,
    int? ageMonths,
    String? phone,
    String? photoUrl,
    String? notes,
  }) async {
    final current = await _patient(id);
    final name = fullName.trim();
    final nameEn = fullNameEn.trim().isEmpty ? name : fullNameEn.trim();
    if (name.length < 2 && nameEn.length < 2) throw HopeFailure('name');
    if (gender != 'Male' && gender != 'Female') throw HopeFailure('gender');
    await _requireSite(site);
    final nextAge = age ?? (ageMonths != null ? ageMonths ~/ 12 : null);
    if (nextAge == null && ageMonths == null) throw HopeFailure('age');
    final now = _now();
    final savedNameEn = nameEn.isEmpty ? name : nameEn;
    final patient = Patient(
      id: current.id,
      qrCode: 'HCS|${current.id}|${savedNameEn.replaceAll('|', '/')}|$site',
      fullName: name.isEmpty ? savedNameEn : name,
      fullNameEn: savedNameEn,
      age: nextAge,
      ageMonths: ageMonths,
      gender: gender,
      phone: _blank(phone),
      location: site,
      campName: current.campName,
      photoUrl: photoUrl == null ? current.photoUrl : _blank(photoUrl),
      createdAt: current.createdAt,
      createdBy: current.createdBy,
      updatedAt: now,
    );
    await _save('patients', patient.toMap());
    if (notes != null) {
      final visits = (await store.all('visits')).map(VisitRec.fromMap).where((visit) => visit.patientId == id).toList()
        ..sort((a, b) => (b.updatedAt ?? b.createdAt ?? DateTime(2000)).compareTo(a.updatedAt ?? a.createdAt ?? DateTime(2000)));
      if (visits.isNotEmpty) {
        final latest = visits.first;
        final vitals = splitVitals(latest.notes);
        final nextNotes = composeVisitNotes(notes, heartRate: vitals.heartRate, spo2: vitals.spo2);
        await _save('visits', _copyVisit(latest, notes: nextNotes.isEmpty ? null : nextNotes, updatedAt: now).toMap());
      }
    }
    return patient;
  }

  /// Removes a patient and the visits, labs, nutrition rows, referrals and
  /// dispenses that point at them. Children go first so SQLite foreign keys
  /// do not abort the delete. Each removal is queued for Supabase.
  Future<void> deletePatient(String id) async {
    await _patient(id);
    final visitIds = (await store.all('visits'))
        .map(VisitRec.fromMap)
        .where((visit) => visit.patientId == id)
        .map((visit) => visit.id)
        .toSet();
    Future<void> dropByVisit(String table) async {
      final rows = await store.all(table);
      for (final row in rows) {
        final visitId = row['visit_id']?.toString();
        final rowId = row['id']?.toString() ?? '';
        if (visitId != null && visitIds.contains(visitId) && rowId.isNotEmpty) {
          await _remove(table, rowId);
        }
      }
    }

    await dropByVisit('pharmacy_dispensing');
    await dropByVisit('nutrition');
    await dropByVisit('referrals');
    await dropByVisit('lab_results');
    for (final visitId in visitIds) {
      await _remove('visits', visitId);
    }
    await _remove('patients', id);
  }

  Future<VisitRec> saveConsultation({
    required String visitId,
    required String doctorId,
    required String? icd10,
    required String? diagnosis,
    required String? treatment,
    required String? notes,
    required List<String> symptoms,
    required List<String> dangerSigns,
    required List<RxLine> prescriptions,
    required List<String> labTests,
    required bool refer,
    required String hospital,
    required String reason,
    double? temperature,
    String? bloodPressure,
    double? weight,
    double? height,
    double? muac,
  }) async {
    final current = await _visit(visitId);
    final patient = await _patient(current.patientId);
    final merged = <LabReq>[];
    final seen = <String>{};
    for (final existing in current.labRequests) {
      if (existing.status == 'done' || labTests.contains(existing.testType)) {
        if (seen.add(existing.testType)) merged.add(existing);
      }
    }
    for (final test in labTests) {
      if (seen.add(test)) merged.add(LabReq(testType: test, status: 'pending'));
    }
    final lines = prescriptions.where((line) => line.drugId.isNotEmpty && line.quantity > 0).toList();
    final now = _now();
    final triage = _triage(
      temperature: temperature ?? current.temperature,
      bloodPressure: bloodPressure ?? current.bloodPressure,
      muac: muac ?? current.muac,
      age: patient.age,
      dangerSigns: dangerSigns,
    );
    final needsWork = lines.any((line) => !line.dispensed) || merged.any((req) => req.status != 'done');
    var visit = VisitRec(
      id: current.id,
      patientId: current.patientId,
      site: current.site,
      visitDate: current.visitDate,
      temperature: temperature ?? current.temperature,
      bloodPressure: _blank(bloodPressure) ?? current.bloodPressure,
      weight: weight ?? current.weight,
      height: height ?? current.height,
      muac: muac ?? current.muac,
      symptoms: symptoms,
      dangerSigns: dangerSigns,
      triageScore: triage.score,
      triageColor: triage.color,
      diagnosis: _blank(diagnosis),
      icd10Code: _blank(icd10),
      treatment: _blank(treatment),
      prescriptions: lines,
      labRequests: merged,
      doctorId: doctorId,
      notes: _blank(notes),
      status: needsWork ? 'consulted' : 'done',
      createdAt: current.createdAt,
      updatedAt: now,
    );
    final labs = (await store.all('lab_results')).map(LabResult.fromMap).where((row) => row.visitId == visit.id);
    if (visit.status != 'waiting' && labs.any((row) => !row.acknowledged)) {
      visit = _copyVisit(visit, status: 'consulted');
    }
    await _save('visits', visit.toMap());
    await _saveNutritionFor(patient, visit);
    if (refer && hospital.trim().isNotEmpty) {
      await addReferral(visitId: visit.id, hospital: hospital.trim(), reason: reason.trim());
    }
    return visit;
  }

  /// Returns null when the line was dispensed, or a failure code.
  Future<String?> dispense({
    required String visitId,
    required String drugId,
    required String dispensedBy,
  }) async {
    final current = await _visit(visitId);
    final index = current.prescriptions.indexWhere((line) => line.drugId == drugId && !line.dispensed);
    if (index < 0) return 'missing';
    final line = current.prescriptions[index];
    final stockRows = await store.all('pharmacy_stock');
    Map<String, Object?>? stockRow;
    for (final row in stockRows) {
      if (row['id'] == drugId) stockRow = row;
    }
    if (stockRow == null) return 'missing';
    final stock = StockItem.fromMap(stockRow);
    if (stock.available <= 0) return 'stockout';
    if (line.quantity > stock.available) return 'insufficient';
    final now = _now();
    final updatedStock = StockItem(
      id: stock.id,
      drugName: stock.drugName,
      quantityIn: stock.quantityIn,
      quantityOut: stock.quantityOut + line.quantity,
      expiryDate: stock.expiryDate,
      site: stock.site,
      unit: stock.unit,
      minLevel: stock.minLevel,
      batchNumber: stock.batchNumber,
      updatedAt: now,
    );
    await _save('pharmacy_stock', updatedStock.toMap());
    await _save(
      'pharmacy_dispensing',
      DispenseRec(
        id: newId('DISP'),
        visitId: visitId,
        drugId: drugId,
        quantity: line.quantity,
        dose: line.dose,
        dispensedBy: dispensedBy,
        dispensedAt: now,
      ).toMap(),
    );
    final lines = [...current.prescriptions];
    lines[index] = line.copyWith(dispensed: true);
    final visit = _copyVisit(current, prescriptions: lines, updatedAt: now, status: 'consulted');
    await _save('visits', (await _settle(visit)).toMap());
    return null;
  }

  Future<LabResult> saveLabResult({
    required String visitId,
    required String testType,
    required String result,
    required String unit,
    required String labTech,
    String? notes,
  }) async {
    final trimmed = result.trim();
    if (trimmed.isEmpty) throw HopeFailure('result');
    final current = await _visit(visitId);
    final now = _now();
    final saved = LabResult(
      id: newId('LAB'),
      visitId: visitId,
      testType: testType,
      result: trimmed,
      unit: unit,
      labTech: labTech,
      notified: true,
      acknowledged: false,
      notes: _blank(notes),
      createdAt: now,
    );
    await _save('lab_results', saved.toMap());
    final requests = current.labRequests
        .map((req) => req.testType == testType ? req.copyWith(status: 'done') : req)
        .toList();
    final visit = _copyVisit(
      current,
      labRequests: requests,
      status: 'consulted',
      updatedAt: now,
    );
    await _save('visits', visit.toMap());
    return saved;
  }

  Future<void> setLabRequestStatus({
    required String visitId,
    required String testType,
    required String status,
  }) async {
    if (status != 'pending' && status != 'in_progress' && status != 'done') {
      throw HopeFailure('status');
    }
    final current = await _visit(visitId);
    var found = false;
    final requests = <LabReq>[];
    for (final req in current.labRequests) {
      if (req.testType == testType) {
        found = true;
        requests.add(req.copyWith(status: status));
      } else {
        requests.add(req);
      }
    }
    if (!found) throw HopeFailure('not_found');
    await _save('visits', _copyVisit(current, labRequests: requests, updatedAt: _now()).toMap());
  }

  /// Adds tests to today's visit at [site], or opens a walk-in visit.
  Future<VisitRec> orderLabTests({
    required String patientId,
    required String site,
    required List<String> tests,
    String? note,
  }) async {
    final wanted = tests.map((test) => test.trim()).where((test) => test.isNotEmpty).toList();
    if (wanted.isEmpty) throw HopeFailure('tests');
    final patient = await _patient(patientId);
    final today = localDate(_now());
    final matches = (await store.all('visits'))
        .map(VisitRec.fromMap)
        .where((visit) => visit.patientId == patientId && visit.site == site && visit.visitDate == today)
        .toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
    final VisitRec current;
    if (matches.isEmpty) {
      current = await _makeVisit(
        patient: patient,
        site: site,
        when: _now(),
        status: 'consulted',
        notes: note,
      );
    } else {
      current = matches.first;
    }
    final merged = [...current.labRequests];
    final seen = merged.map((req) => req.testType).toSet();
    var added = false;
    for (final test in wanted) {
      if (seen.add(test)) {
        merged.add(LabReq(testType: test, status: 'pending'));
        added = true;
      }
    }
    final notes = _appendNote(current.notes, note);
    if (!added && notes == current.notes) return current;
    final updated = _copyVisit(
      current,
      labRequests: merged,
      notes: notes,
      updatedAt: _now(),
    );
    await _save('visits', updated.toMap());
    return updated;
  }

  Future<void> acknowledgeVisitLabs(String visitId) async {
    final rows = await store.all('lab_results');
    for (final row in rows) {
      final lab = LabResult.fromMap(row);
      if (lab.visitId != visitId || lab.acknowledged) continue;
      await _save(
        'lab_results',
        LabResult(
          id: lab.id,
          visitId: lab.visitId,
          testType: lab.testType,
          result: lab.result,
          unit: lab.unit,
          labTech: lab.labTech,
          notified: lab.notified,
          acknowledged: true,
          notes: lab.notes,
          createdAt: lab.createdAt,
        ).toMap(),
      );
    }
    final visit = await _settle(await _visit(visitId));
    await _save('visits', visit.toMap());
  }

  Future<NutritionRec> recordNutrition({
    required String visitId,
    double? muac,
    double? weight,
    double? height,
    bool oedema = false,
  }) async {
    final visit = await _visit(visitId);
    final patient = await _patient(visit.patientId);
    final updated = _copyVisit(
      visit,
      muac: muac ?? visit.muac,
      weight: weight ?? visit.weight,
      height: height ?? visit.height,
      updatedAt: _now(),
    );
    await _save('visits', updated.toMap());
    return _saveNutritionFor(patient, updated, oedema: oedema);
  }

  Future<ReferralRec> addReferral({
    required String visitId,
    required String hospital,
    required String reason,
    String status = 'Pending',
  }) async {
    if (!_referralStatus(status)) throw HopeFailure('status');
    final existing = (await store.all('referrals')).map(ReferralRec.fromMap).where((row) {
      return row.visitId == visitId && row.status != 'Completed';
    }).toList();
    final now = _now();
    if (existing.isNotEmpty) {
      final current = existing.first;
      final updated = ReferralRec(
        id: current.id,
        visitId: current.visitId,
        hospitalName: hospital,
        reason: reason.isEmpty ? current.reason : reason,
        status: current.status,
        createdAt: current.createdAt,
        updatedAt: now,
      );
      await _save('referrals', updated.toMap());
      return updated;
    }
    final created = ReferralRec(
      id: newId('REF'),
      visitId: visitId,
      hospitalName: hospital,
      reason: reason,
      status: status,
      createdAt: now,
      updatedAt: now,
    );
    await _save('referrals', created.toMap());
    return created;
  }

  Future<void> setReferralStatus(String id, String status) async {
    if (!_referralStatus(status)) throw HopeFailure('status');
    final rows = await store.all('referrals');
    for (final row in rows) {
      if (row['id'] != id) continue;
      final current = ReferralRec.fromMap(row);
      await _save(
        'referrals',
        ReferralRec(
          id: current.id,
          visitId: current.visitId,
          hospitalName: current.hospitalName,
          reason: current.reason,
          status: status,
          createdAt: current.createdAt,
          updatedAt: _now(),
        ).toMap(),
      );
      return;
    }
    throw HopeFailure('not_found');
  }

  Future<List<Map<String, Object?>>> pendingSync() async {
    final rows = await store.all('sync_queue');
    final pending = rows.where((row) => isRetryableQueueRow(row['status'], row['retry_count'])).toList();
    return orderSyncQueue(pending);
  }

  Future<Map<String, Object?>?> findRow(String table, String id) async {
    final rows = await store.all(table);
    for (final row in rows) {
      if (row['id']?.toString() == id) return row;
    }
    return null;
  }

  Future<bool> hasUnsyncedChange(String table, String recordId) async {
    final rows = await store.all('sync_queue');
    for (final row in rows) {
      if (row['table_name']?.toString() != table || row['record_id']?.toString() != recordId) {
        continue;
      }
      if (queueBlocksPull(row['status'])) return true;
    }
    return false;
  }

  Future<void> markSynced(String id) async {
    final rows = await store.all('sync_queue');
    for (final row in rows) {
      if (row['id'] != id) continue;
      final updated = Map<String, Object?>.from(row);
      updated['status'] = 'synced';
      updated['synced_at'] = timestampIso(_now());
      updated['last_error'] = null;
      await store.upsert('sync_queue', updated);
    }
  }

  Future<void> markSyncError(String id, String error) async {
    final rows = await store.all('sync_queue');
    for (final row in rows) {
      if (row['id'] != id) continue;
      final updated = Map<String, Object?>.from(row);
      updated['status'] = 'error';
      updated['retry_count'] = (asInt(row['retry_count']) ?? 0) + 1;
      updated['last_error'] = error;
      await store.upsert('sync_queue', updated);
    }
  }

  Future<String?> meta(String key) async {
    final rows = await store.all('meta');
    for (final row in rows) {
      if (row['id'] == key) return asString(row['value']);
    }
    return null;
  }

  Future<void> setMeta(String key, String value) async {
    await store.upsert('meta', {'id': key, 'value': value});
  }

  /// Applies a server row locally without queueing it again.
  Future<void> applyRemote(String table, Map<String, Object?> row) async {
    await store.upsert(table, projectRow(table, row));
  }

  Future<VisitRec> _makeVisit({
    required Patient patient,
    required String site,
    required DateTime when,
    double? temperature,
    String? bloodPressure,
    double? weight,
    double? height,
    double? muac,
    List<String> symptoms = const [],
    List<String> dangerSigns = const [],
    String status = 'waiting',
    String? notes,
  }) async {
    final triage = _triage(
      temperature: temperature,
      bloodPressure: bloodPressure,
      muac: muac,
      age: patient.age,
      dangerSigns: dangerSigns,
    );
    final visit = VisitRec(
      id: newId('VIS'),
      patientId: patient.id,
      site: site,
      visitDate: localDate(when),
      temperature: temperature,
      bloodPressure: _blank(bloodPressure),
      weight: weight,
      height: height,
      muac: muac,
      symptoms: symptoms,
      dangerSigns: dangerSigns,
      triageScore: triage.score,
      triageColor: triage.color,
      diagnosis: null,
      icd10Code: null,
      treatment: null,
      prescriptions: const [],
      labRequests: const [],
      doctorId: null,
      notes: _blank(notes),
      status: status,
      createdAt: when,
      updatedAt: when,
    );
    await _save('visits', visit.toMap());
    await _saveNutritionFor(patient, visit);
    return visit;
  }

  Future<NutritionRec> _saveNutritionFor(Patient patient, VisitRec visit, {bool oedema = false}) async {
    final child = patient.isUnderFive || (visit.muac != null && (patient.age == null || patient.age! < 5));
    final hasMeasure = visit.muac != null || (visit.weight != null && visit.height != null) || oedema;
    if (!child || !hasMeasure) {
      return NutritionRec(
        id: 'NUT-${visit.id}',
        visitId: visit.id,
        muac: visit.muac,
        weightKg: visit.weight,
        heightCm: visit.height,
        oedema: oedema,
        whz: null,
        bmiz: null,
        bmi: null,
        status: 'Unknown',
        referToOtp: false,
        referToSfp: false,
        needsInpatient: false,
        notes: null,
        createdAt: _now(),
      );
    }
    final assessment = assessNutrition(
      muacCm: visit.muac,
      weightKg: visit.weight,
      heightCm: visit.height,
      ageYears: patient.age,
      ageMonths: patient.ageMonths,
      gender: patient.gender,
      oedema: oedema,
    );
    final existing = (await store.all('nutrition')).map(NutritionRec.fromMap).where((row) => row.visitId == visit.id);
    final id = existing.isEmpty ? newId('NUT') : existing.first.id;
    final saved = NutritionRec(
      id: id,
      visitId: visit.id,
      muac: assessment.muacCm ?? visit.muac,
      weightKg: visit.weight,
      heightCm: visit.height,
      oedema: oedema,
      whz: assessment.whz,
      bmiz: assessment.bmiz,
      bmi: assessment.bmi,
      status: assessment.statusStored,
      referToOtp: assessment.referToOtp,
      referToSfp: assessment.referToSfp,
      needsInpatient: assessment.needsInpatient,
      notes: assessment.notesEn.join('\n'),
      createdAt: existing.isEmpty ? _now() : existing.first.createdAt,
    );
    await _save('nutrition', saved.toMap());
    return saved;
  }

  Future<VisitRec> _settle(VisitRec visit) async {
    if (visit.status == 'waiting') return visit;
    final labs = (await store.all('lab_results')).map(LabResult.fromMap).where((row) => row.visitId == visit.id);
    final unacked = labs.any((row) => !row.acknowledged);
    final open = visit.hasUndispensed || visit.hasPendingLab || unacked;
    return _copyVisit(visit, status: open ? 'consulted' : 'done', updatedAt: _now());
  }

  Future<String> _nextPatientId(String site) async {
    final settings = await _readSettings();
    var code = '';
    for (final item in settings.sites) {
      if (item.id == site && item.code.isNotEmpty) {
        code = item.code;
        break;
      }
    }
    if (code.isEmpty) code = siteCode(site);
    final key = 'seq-$code';
    final current = int.tryParse(await meta(key) ?? '') ?? 0;
    final next = current + 1;
    await setMeta(key, '$next');
    return 'HCS-$code-${next.toString().padLeft(4, '0')}';
  }

  Future<SystemSettings> _readSettings() async {
    final rows = await store.all('system_settings');
    for (final row in rows) {
      if (row['id'] == kSettingsId) return SystemSettings.fromMap(row);
    }
    if (rows.isNotEmpty) return SystemSettings.fromMap(rows.first);
    return SystemSettings.defaults(now: _now());
  }

  Future<void> saveSettings(SystemSettings settings) async {
    final nameEn = settings.appNameEn.trim();
    final nameAr = settings.appNameAr.trim();
    if (nameEn.length < 2 && nameAr.length < 2) throw HopeFailure('name');
    if (settings.defaultLanguage != 'ar' && settings.defaultLanguage != 'en') {
      throw HopeFailure('language');
    }
    if (!kCurrencies.contains(settings.currency)) throw HopeFailure('currency');
    if (settings.epidemicAlertThreshold < 1) throw HopeFailure('threshold');
    if (settings.lowStockThreshold < 0) throw HopeFailure('threshold');
    if (settings.expiryWarningDays < 1) throw HopeFailure('threshold');
    if (settings.totalAllocatedBudget < 0) throw HopeFailure('amount');
    if (settings.sites.isEmpty || !settings.sites.any((site) => site.enabled)) {
      throw HopeFailure('site');
    }
    final ids = <String>{};
    final codes = <String>{};
    for (final site in settings.sites) {
      if (site.id.trim().isEmpty || site.en.trim().isEmpty || site.ar.trim().isEmpty) {
        throw HopeFailure('site');
      }
      final code = site.code.trim().toUpperCase();
      if (code.length < 2 || code.length > 6) throw HopeFailure('site');
      if (!ids.add(site.id) || !codes.add(code)) throw HopeFailure('site');
    }
    await _save(
      'system_settings',
      settings
          .copyWith(
            appNameEn: nameEn.isEmpty ? nameAr : nameEn,
            appNameAr: nameAr.isEmpty ? nameEn : nameAr,
            updatedAt: _now(),
          )
          .toMap(),
    );
  }

  Future<void> saveOrganization(Organization org) async {
    final nameEn = org.nameEn.trim();
    final nameAr = org.nameAr.trim();
    if (nameEn.length < 2 && nameAr.length < 2) throw HopeFailure('name');
    final code = org.shortCode.trim().toUpperCase();
    if (code.length < 2 || code.length > 8) throw HopeFailure('code');
    if (!validHex(org.primaryColor) || !validHex(org.secondaryColor)) {
      throw HopeFailure('color');
    }
    if (!kPartnershipStatuses.contains(org.partnershipStatus)) {
      throw HopeFailure('status');
    }
    final logo = org.logoData?.trim();
    if (logo != null && logo.length > 200000) throw HopeFailure('logo');
    final others = (await store.all('organizations')).map(Organization.fromMap);
    if (others.any((row) => row.id != org.id && row.shortCode.toUpperCase() == code)) {
      throw HopeFailure('code');
    }
    final saved = org.copyWith(
      nameEn: nameEn.isEmpty ? nameAr : nameEn,
      nameAr: nameAr.isEmpty ? nameEn : nameAr,
      shortCode: code,
      primaryColor: normalizeHex(org.primaryColor),
      secondaryColor: normalizeHex(org.secondaryColor),
      logoData: logo == null || logo.isEmpty ? null : logo,
      clearLogo: logo == null || logo.isEmpty,
      updatedAt: _now(),
    );
    await _save('organizations', saved.toMap());
    if (saved.isPrimary) {
      for (final other in others) {
        if (other.id == saved.id || !other.isPrimary) continue;
        await _save('organizations', other.copyWith(isPrimary: false, updatedAt: _now()).toMap());
      }
    }
  }

  /// Deletes a partner organization. The built-in HOPE row is refused.
  ///
  /// Users and financial records that pointed at it are detached first, and
  /// the device's active organization falls back to HOPE when it was the one
  /// removed. The organization DELETE is queued after those updates.
  Future<void> deleteOrganization(String id) async {
    if (id == kHopeOrgId) throw HopeFailure('protected');
    final rows = await store.all('organizations');
    Organization? target;
    for (final row in rows) {
      if (row['id'] == id) target = Organization.fromMap(row);
    }
    if (target == null) throw HopeFailure('not_found');
    final now = _now();
    for (final account in (await store.all('users')).map(AppUser.fromMap)) {
      if (account.organizationId != id) continue;
      await _save(
        'users',
        AppUser(
          id: account.id,
          fullName: account.fullName,
          fullNameEn: account.fullNameEn,
          role: account.role,
          site: account.site,
          username: account.username,
          passwordHash: account.passwordHash,
          passwordSalt: account.passwordSalt,
          active: account.active,
        ).toMap(),
      );
    }
    for (final record in (await store.all('financial_records')).map(FinancialRecord.fromMap)) {
      if (record.organizationId != id) continue;
      await _save(
        'financial_records',
        FinancialRecord(
          id: record.id,
          kind: record.kind,
          category: record.category,
          amount: record.amount,
          currency: record.currency,
          recordDate: record.recordDate,
          site: record.site,
          organizationId: null,
          partnerName: record.partnerName,
          referenceNo: record.referenceNo,
          notes: record.notes,
          createdAt: record.createdAt,
          updatedAt: now,
        ).toMap(),
      );
    }
    final settings = await _readSettings();
    if (settings.activeOrganizationId == id) {
      await saveSettings(settings.copyWith(activeOrganizationId: kHopeOrgId));
    }
    await _remove('organizations', id);
  }

  /// Full on-device snapshot. Used by the admin backup. Nothing is deleted.
  Future<Map<String, Object?>> exportBackup() async {
    const tables = <String>[...kSyncTables, 'sync_queue', 'meta'];
    final payload = <String, Object?>{};
    for (final table in tables) {
      payload[table] = await store.all(table);
    }
    return {
      'format': kHopeBackupFormat,
      'format_version': kHopeBackupVersion,
      'exported_at': timestampIso(_now()),
      'tables': payload,
    };
  }

  /// Merges a backup into the live register.
  ///
  /// Rows already on the device are kept when they are newer or still waiting
  /// to sync. Rows that exist only on the device are never deleted.
  Future<int> mergeBackup(Map<String, Object?> backup) async {
    if (backup['format'] != kHopeBackupFormat) throw HopeFailure('backup');
    final rawTables = backup['tables'];
    if (rawTables is! Map) throw HopeFailure('backup');
    var applied = 0;
    for (final table in kSyncTables) {
      final rawRows = rawTables[table];
      if (rawRows is! List) continue;
      for (final item in rawRows) {
        if (item is! Map) continue;
        final row = item.map((key, value) => MapEntry(key.toString(), value));
        final id = row['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        final local = await findRow(table, id);
        final pending = await hasUnsyncedChange(table, id);
        final decision = decideRemoteApply(
          tracksUpdatedAt: kTracksUpdatedAt.contains(table),
          localExists: local != null,
          pendingLocal: pending,
          localUpdatedAt: parseTimestamp(local?['updated_at']),
          remoteUpdatedAt: parseTimestamp(row['updated_at']),
        );
        if (decision == RemoteApply.keepLocal) continue;
        await _save(table, mergeRemoteRow(table: table, remote: row, local: local));
        applied++;
      }
    }
    return applied;
  }

  Future<FinancialRecord> saveFinancial(FinancialRecord record) async {
    if (!kFinanceKinds.contains(record.kind)) throw HopeFailure('kind');
    if (financeCategoryById(record.category) == null) throw HopeFailure('category');
    if (!kCurrencies.contains(record.currency)) throw HopeFailure('currency');
    if (record.amount < 0) throw HopeFailure('amount');
    final day = record.recordDate.trim();
    if (DateTime.tryParse(day) == null) throw HopeFailure('date');
    final now = _now();
    final saved = FinancialRecord(
      id: record.id.isEmpty ? newId('FIN') : record.id,
      kind: record.kind,
      category: record.category,
      amount: record.amount,
      currency: record.currency,
      recordDate: day.length >= 10 ? day.substring(0, 10) : day,
      site: _blank(record.site),
      organizationId: _blank(record.organizationId),
      partnerName: _blank(record.partnerName),
      referenceNo: _blank(record.referenceNo),
      notes: _blank(record.notes),
      createdAt: record.createdAt ?? now,
      updatedAt: now,
    );
    await _save('financial_records', saved.toMap());
    return saved;
  }

  Future<void> deleteFinancial(String id) async {
    final rows = await store.all('financial_records');
    final found = rows.any((row) => row['id'] == id);
    if (!found) throw HopeFailure('not_found');
    await _remove('financial_records', id);
  }

  Future<AppUser> createUser({
    required String fullName,
    required String fullNameEn,
    required String role,
    required String site,
    required String username,
    required String password,
    String? organizationId,
    bool active = true,
  }) async {
    final name = fullName.trim();
    final nameEn = fullNameEn.trim();
    if (name.length < 2 && nameEn.length < 2) throw HopeFailure('name');
    if (!kRoles.any((item) => item.id == role)) throw HopeFailure('role');
    await _requireSite(site);
    final handle = username.trim().toLowerCase();
    if (handle.length < 3 || handle.contains(' ')) throw HopeFailure('username');
    if (password.length < 4) throw HopeFailure('password');
    await _requireOrganization(organizationId);
    final users = (await store.all('users')).map(AppUser.fromMap);
    if (users.any((user) => user.username.toLowerCase() == handle)) {
      throw HopeFailure('username');
    }
    final salt = 'hcs-$handle-${_now().millisecondsSinceEpoch}';
    final user = AppUser(
      id: newId('USER'),
      fullName: name.isEmpty ? nameEn : name,
      fullNameEn: nameEn.isEmpty ? name : nameEn,
      role: role,
      site: site,
      username: handle,
      passwordHash: hashPassword(password, salt),
      passwordSalt: salt,
      active: active,
      organizationId: _blank(organizationId),
    );
    await _save('users', user.toMap());
    return user;
  }

  Future<AppUser> updateUser({
    required String id,
    String? role,
    String? site,
    String? organizationId,
    bool? active,
    bool clearOrganization = false,
  }) async {
    final current = await _user(id);
    final nextRole = role ?? current.role;
    final nextSite = site ?? current.site;
    if (!kRoles.any((item) => item.id == nextRole)) throw HopeFailure('role');
    await _requireSite(nextSite);
    if (!clearOrganization) await _requireOrganization(organizationId ?? current.organizationId);
    final nextActive = active ?? current.active;
    if (current.role == 'Admin' && current.active && (nextRole != 'Admin' || !nextActive)) {
      final admins = (await store.all('users'))
          .map(AppUser.fromMap)
          .where((user) => user.id != id && user.role == 'Admin' && user.active);
      if (admins.isEmpty) throw HopeFailure('last_admin');
    }
    final user = AppUser(
      id: current.id,
      fullName: current.fullName,
      fullNameEn: current.fullNameEn,
      role: nextRole,
      site: nextSite,
      username: current.username,
      passwordHash: current.passwordHash,
      passwordSalt: current.passwordSalt,
      active: nextActive,
      organizationId: clearOrganization ? null : (organizationId ?? current.organizationId),
    );
    await _save('users', user.toMap());
    return user;
  }

  Future<void> resetUserPassword({required String id, required String password}) async {
    if (password.length < 4) throw HopeFailure('password');
    final current = await _user(id);
    final salt = 'hcs-${current.username}-${_now().millisecondsSinceEpoch}';
    final user = AppUser(
      id: current.id,
      fullName: current.fullName,
      fullNameEn: current.fullNameEn,
      role: current.role,
      site: current.site,
      username: current.username,
      passwordHash: hashPassword(password, salt),
      passwordSalt: salt,
      active: current.active,
      organizationId: current.organizationId,
    );
    await _save('users', user.toMap());
  }

  Future<MedicalDirective> saveDirective(MedicalDirective directive) async {
    final title = directive.title.trim();
    final body = directive.body.trim();
    if (title.length < 2) throw HopeFailure('title');
    if (body.length < 2) throw HopeFailure('body');
    if (!kDirectiveRoles.contains(directive.targetRole)) throw HopeFailure('role');
    if (!kDirectivePriorities.contains(directive.priority)) throw HopeFailure('priority');
    if (!kDirectiveStatuses.contains(directive.status)) throw HopeFailure('status');
    final site = directive.targetSite.trim().isEmpty ? 'All' : directive.targetSite.trim();
    if (site != 'All') await _requireSite(site);
    final now = _now();
    final saved = MedicalDirective(
      id: directive.id.isEmpty ? newId('DIR') : directive.id,
      title: title,
      body: body,
      targetRole: directive.targetRole,
      targetSite: site,
      priority: directive.priority,
      status: directive.status,
      authorId: _blank(directive.authorId),
      statusNote: _blank(directive.statusNote),
      acknowledgedBy: _blank(directive.acknowledgedBy),
      createdAt: directive.createdAt ?? now,
      updatedAt: now,
    );
    await _save('medical_directives', saved.toMap());
    return saved;
  }

  Future<MedicalDirective> updateDirectiveStatus({
    required String id,
    required String status,
    required String actorId,
    String? note,
  }) async {
    if (!kDirectiveStatuses.contains(status)) throw HopeFailure('status');
    final rows = await store.all('medical_directives');
    MedicalDirective? current;
    for (final row in rows) {
      if (row['id'] == id) current = MedicalDirective.fromMap(row);
    }
    if (current == null) throw HopeFailure('not_found');
    final saved = MedicalDirective(
      id: current.id,
      title: current.title,
      body: current.body,
      targetRole: current.targetRole,
      targetSite: current.targetSite,
      priority: current.priority,
      status: status,
      authorId: current.authorId,
      statusNote: _blank(note) ?? current.statusNote,
      acknowledgedBy: actorId,
      createdAt: current.createdAt,
      updatedAt: _now(),
    );
    await _save('medical_directives', saved.toMap());
    return saved;
  }

  Future<MedicalReport> saveMedicalReport(MedicalReport report) async {
    final title = report.title.trim();
    if (title.length < 2) throw HopeFailure('title');
    final site = report.site.trim().isEmpty ? 'All' : report.site.trim();
    if (site != 'All') await _requireSite(site);
    final now = _now();
    final saved = MedicalReport(
      id: report.id.isEmpty ? newId('MDR') : report.id,
      title: title,
      site: site,
      periodStart: _blank(report.periodStart),
      periodEnd: _blank(report.periodEnd),
      clinicalLoad: _blank(report.clinicalLoad),
      epidemicWarnings: _blank(report.epidemicWarnings),
      drugShortages: _blank(report.drugShortages),
      labTurnaround: _blank(report.labTurnaround),
      referralBottlenecks: _blank(report.referralBottlenecks),
      recommendations: _blank(report.recommendations),
      authorId: _blank(report.authorId),
      createdAt: report.createdAt ?? now,
      updatedAt: now,
    );
    await _save('medical_reports', saved.toMap());
    return saved;
  }

  Future<void> _requireSite(String site) async {
    if (site == 'All') return;
    final settings = await _readSettings();
    if (!settings.sites.any((item) => item.id == site)) throw HopeFailure('site');
  }

  Future<void> _requireOrganization(String? id) async {
    final orgId = _blank(id);
    if (orgId == null) return;
    final rows = await store.all('organizations');
    if (!rows.any((row) => row['id'] == orgId)) throw HopeFailure('organization');
  }

  Future<AppUser> _user(String id) async {
    final rows = await store.all('users');
    for (final row in rows) {
      if (row['id'] == id) return AppUser.fromMap(row);
    }
    throw HopeFailure('not_found');
  }

  Future<void> _remove(String table, String id) async {
    await store.delete(table, id);
    final existing = await store.all('sync_queue');
    for (final queued in existing) {
      if (queued['table_name'] == table && queued['record_id'] == id && queued['status'] == 'pending') {
        await store.delete('sync_queue', queued['id'].toString());
      }
    }
    await store.upsert('sync_queue', {
      'id': newId('SYNC'),
      'table_name': table,
      'record_id': id,
      'operation': 'DELETE',
      'payload': jsonEncode({'id': id}),
      'created_at': timestampIso(_now()),
      'synced_at': null,
      'status': 'pending',
      'retry_count': 0,
      'last_error': null,
    });
  }

  Future<void> _save(String table, Map<String, Object?> row) async {
    await store.upsert(table, row);
    if (table == 'sync_queue' || table == 'meta') return;
    final recordId = row['id']?.toString() ?? '';
    final existing = await store.all('sync_queue');
    for (final queued in existing) {
      if (queued['table_name'] == table && queued['record_id'] == recordId && queued['status'] == 'pending') {
        await store.delete('sync_queue', queued['id'].toString());
      }
    }
    await store.upsert('sync_queue', {
      'id': newId('SYNC'),
      'table_name': table,
      'record_id': recordId,
      'operation': 'UPDATE',
      'payload': jsonEncode(row),
      'created_at': timestampIso(_now()),
      'synced_at': null,
      'status': 'pending',
      'retry_count': 0,
      'last_error': null,
    });
  }

  Future<VisitRec> _visit(String id) async {
    final rows = await store.all('visits');
    for (final row in rows) {
      if (row['id'] == id) return VisitRec.fromMap(row);
    }
    throw HopeFailure('not_found');
  }

  Future<Patient> _patient(String id) async {
    final rows = await store.all('patients');
    for (final row in rows) {
      if (row['id'] == id) return Patient.fromMap(row);
    }
    throw HopeFailure('not_found');
  }

  TriageResult _triage({
    double? temperature,
    String? bloodPressure,
    double? muac,
    int? age,
    List<String> dangerSigns = const [],
  }) {
    return evaluateTriage(VitalsInput(
      temperatureC: temperature,
      bloodPressure: bloodPressure,
      muacCm: muac,
      ageYears: age,
      dangerSigns: dangerSigns,
    ));
  }
}

class HopeFailure implements Exception {
  HopeFailure(this.code);
  final String code;
  @override
  String toString() => code;
}

bool _referralStatus(String status) {
  return status == 'Pending' || status == 'Arrived' || status == 'Completed' || status == 'Escalated';
}

String? _blank(String? value) {
  final text = value?.trim();
  if (text == null || text.isEmpty) return null;
  return text;
}

String? _appendNote(String? current, String? extra) {
  final base = _blank(current);
  final add = _blank(extra);
  if (add == null) return base;
  if (base == null) return add;
  if (base.contains(add)) return base;
  return '$base\n$add';
}

const Object _unchanged = Object();

VisitRec _copyVisit(
  VisitRec visit, {
  double? temperature,
  String? bloodPressure,
  double? weight,
  double? height,
  double? muac,
  List<RxLine>? prescriptions,
  List<LabReq>? labRequests,
  String? status,
  DateTime? updatedAt,
  Object? notes = _unchanged,
}) {
  return VisitRec(
    id: visit.id,
    patientId: visit.patientId,
    site: visit.site,
    visitDate: visit.visitDate,
    temperature: temperature ?? visit.temperature,
    bloodPressure: bloodPressure ?? visit.bloodPressure,
    weight: weight ?? visit.weight,
    height: height ?? visit.height,
    muac: muac ?? visit.muac,
    symptoms: visit.symptoms,
    dangerSigns: visit.dangerSigns,
    triageScore: visit.triageScore,
    triageColor: visit.triageColor,
    diagnosis: visit.diagnosis,
    icd10Code: visit.icd10Code,
    treatment: visit.treatment,
    prescriptions: prescriptions ?? visit.prescriptions,
    labRequests: labRequests ?? visit.labRequests,
    doctorId: visit.doctorId,
    notes: identical(notes, _unchanged) ? visit.notes : notes as String?,
    status: status ?? visit.status,
    createdAt: visit.createdAt,
    updatedAt: updatedAt ?? visit.updatedAt,
  );
}

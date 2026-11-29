import 'dart:convert';

import '../algorithms/nutrition_algorithm.dart';
import '../algorithms/triage_algorithm.dart';
import '../clinical/catalog.dart';
import '../models/records.dart';
import '../security/password.dart';
import 'format.dart';
import 'hope_store.dart';
import 'seed_data.dart';
import 'sync_codec.dart';

class HopeRepository {
  HopeRepository(this.store, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final HopeStore store;
  final DateTime Function() _now;

  Future<void> init() async {
    await store.init();
    final users = await store.all('users');
    if (users.isEmpty) {
      await seedCaravan(store, now: _now());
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
    );
    return (patient: patient, visit: visit);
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
      notes: null,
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
    final code = siteCode(site);
    final key = 'seq-$code';
    final current = int.tryParse(await meta(key) ?? '') ?? 0;
    final next = current + 1;
    await setMeta(key, '$next');
    return 'HCS-$code-${next.toString().padLeft(4, '0')}';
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

bool _referralStatus(String status) => status == 'Pending' || status == 'Arrived' || status == 'Completed';

String? _blank(String? value) {
  final text = value?.trim();
  if (text == null || text.isEmpty) return null;
  return text;
}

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
    notes: visit.notes,
    status: status ?? visit.status,
    createdAt: visit.createdAt,
    updatedAt: updatedAt ?? visit.updatedAt,
  );
}

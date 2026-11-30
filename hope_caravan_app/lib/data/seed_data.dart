import '../algorithms/nutrition_algorithm.dart';
import '../algorithms/triage_algorithm.dart';
import '../clinical/catalog.dart';
import '../models/records.dart';
import '../security/seed_accounts.dart';
import 'format.dart';
import 'hope_store.dart';

/// Loads a realistic Darfur caravan dataset the first time the device database is empty.
///
/// Dates are relative to [now] so "today" on the dashboard is the day the app is opened.
final Map<String, Set<String>> _seedSeen = {};

/// Inserts a seed row only when that id is not already stored.
///
/// Seed data must never replace a record the clinic has already written.
Future<void> seedInsert(HopeStore store, String table, Map<String, Object?> row) async {
  final seen = _seedSeen.putIfAbsent(table, () => <String>{});
  if (seen.isEmpty) {
    for (final existing in await store.all(table)) {
      final existingId = existing['id']?.toString();
      if (existingId != null && existingId.isNotEmpty) seen.add(existingId);
    }
  }
  final id = row['id']?.toString() ?? '';
  if (id.isNotEmpty && seen.contains(id)) return;
  await store.upsert(table, row);
  if (id.isNotEmpty) seen.add(id);
}

Future<void> seedCaravan(HopeStore store, {required DateTime now}) async {
  _seedSeen.clear();
  final users = await store.all('users');
  final patients = await store.all('patients');
  if (users.isNotEmpty || patients.isNotEmpty) return;
  final seq = _Seq();
  await _users(store);
  await _stock(store, now);
  for (final site in kSites) {
    await _siteDay(store, site, now, seq);
  }
  await _history(store, now, seq);
  await _burn(store, now);
  for (final site in kSites) {
    final count = seq.patients[site.id] ?? 0;
    await seedInsert(store, 'meta', {'id': 'seq-${site.code}', 'value': '$count'});
  }
  await seedInsert(store, 'meta', {'id': 'seed', 'value': '1'});
}

Future<void> _users(HopeStore store) async {
  Future<void> add({
    required String id,
    required String ar,
    required String en,
    required String role,
    required String site,
    required String username,
  }) async {
    final hash = kSeededPasswordHashes[username];
    if (hash == null) {
      throw StateError('No seeded password hash for $username');
    }
    final user = AppUser(
      id: id,
      fullName: ar,
      fullNameEn: en,
      role: role,
      site: site,
      username: username,
      passwordHash: hash,
      passwordSalt: 'hcs-$username',
      active: true,
    );
    await seedInsert(store, 'users', user.toMap());
  }

  await add(
    id: 'user-admin',
    ar: 'مدير النظام',
    en: 'System Admin',
    role: 'Admin',
    site: 'All',
    username: 'admin',
  );
  await add(
    id: 'user-viewer',
    ar: 'عرض الممول',
    en: 'Donor Viewer',
    role: 'Viewer',
    site: 'All',
    username: 'viewer',
  );
  await add(
    id: 'user-director',
    ar: 'د. المدير الطبي العام',
    en: 'General Medical Director',
    role: 'MedicalDirector',
    site: 'All',
    username: 'director',
  );

  const staff = {
    'Tawila': [
      ('Doctor', 'د. سارة عثمان', 'Dr. Sara Osman'),
      ('Nurse', 'مريم آدم', 'Mariam Adam'),
      ('Pharmacist', 'يوسف إبراهيم', 'Yousif Ibrahim'),
      ('Lab', 'خديجة علي', 'Khadija Ali'),
    ],
    'El Fasher': [
      ('Doctor', 'د. موسى عبد الله', 'Dr. Musa Abdalla'),
      ('Nurse', 'حواء إسحاق', 'Hawwa Ishag'),
      ('Pharmacist', 'آدم سليمان', 'Adam Suleiman'),
      ('Lab', 'فاطمة عمر', 'Fatima Omar'),
    ],
    'El Geneina': [
      ('Doctor', 'د. إبراهيم هارون', 'Dr. Ibrahim Haroun'),
      ('Nurse', 'آمنة أبكر', 'Amna Abakar'),
      ('Pharmacist', 'إسحاق موسى', 'Ishag Musa'),
      ('Lab', 'زينب يوسف', 'Zeinab Yousif'),
    ],
    'Zalingei': [
      ('Doctor', 'د. فاطنة محمد', 'Dr. Fatna Mohammed'),
      ('Nurse', 'حليمة آدم', 'Halima Adam'),
      ('Pharmacist', 'عمر جبريل', 'Omar Jibril'),
      ('Lab', 'مريم علي', 'Mariam Ali'),
    ],
    'Nyala': [
      ('Doctor', 'د. عبد الله الشريف', 'Dr. Abdalla El Sharif'),
      ('Nurse', 'سعاد عثمان', 'Suad Osman'),
      ('Pharmacist', 'خالد محمد', 'Khalid Mohammed'),
      ('Lab', 'نور الهدى حسن', 'Nur Alhuda Hassan'),
    ],
  };

  for (final entry in staff.entries) {
    final site = entry.key;
    for (final person in entry.value) {
      final role = person.$1;
      final username = _username(role, site);
      await add(
        id: _userId(role, site),
        ar: person.$2,
        en: person.$3,
        role: role,
        site: site,
        username: username,
      );
    }
  }
}

Future<void> _stock(HopeStore store, DateTime now) async {
  for (final site in kSites) {
    for (final drug in kDrugs) {
      var quantityIn = 500;
      var quantityOut = 20;
      var expiry = localDate(now.add(const Duration(days: 420)));
      if (site.id == 'Tawila' && drug.key == 'AMOX') {
        quantityIn = 80;
        quantityOut = 56;
        expiry = localDate(now.add(const Duration(days: 200)));
      } else if (site.id == 'Nyala' && drug.key == 'ORS') {
        quantityIn = 400;
        quantityOut = 20;
        expiry = localDate(now.add(const Duration(days: 18)));
      } else if (site.id == 'El Geneina' && drug.key == 'RUTF') {
        quantityIn = 0;
        quantityOut = 0;
        expiry = localDate(now.add(const Duration(days: 300)));
      }
      final item = StockItem(
        id: stockId(site.id, drug.key),
        drugName: drug.en,
        quantityIn: quantityIn,
        quantityOut: quantityOut,
        expiryDate: expiry,
        site: site.id,
        unit: drug.unitEn,
        minLevel: drug.minLevel,
        batchNumber: 'HCS-2026-${drug.key}',
        updatedAt: now,
      );
      await seedInsert(store, 'pharmacy_stock', item.toMap());
    }
  }
}

Future<void> _burn(HopeStore store, DateTime now) async {
  // 4 amoxicillin tablets a day for 14 days at Tawila, so the forecast has a real burn rate.
  for (var ago = 0; ago < 14; ago++) {
    final when = DateTime(now.year, now.month, now.day, 16).subtract(Duration(days: ago));
    final row = DispenseRec(
      id: 'DISP-AMOX-${ago.toString().padLeft(2, '0')}',
      visitId: null,
      drugId: stockId('Tawila', 'AMOX'),
      quantity: 4,
      dose: 'field consumption',
      dispensedBy: _userId('Pharmacist', 'Tawila'),
      dispensedAt: when,
    );
    await seedInsert(store, 'pharmacy_dispensing', row.toMap());
  }
  for (final site in kSites) {
    final row = DispenseRec(
      id: 'DISP-PARA-${site.code}',
      visitId: null,
      drugId: stockId(site.id, 'PARA'),
      quantity: 10,
      dose: 'today',
      dispensedBy: _userId('Pharmacist', site.id),
      dispensedAt: DateTime(now.year, now.month, now.day, 11),
    );
    await seedInsert(store, 'pharmacy_dispensing', row.toMap());
  }
}

Future<void> _siteDay(HopeStore store, SiteInfo site, DateTime now, _Seq seq) async {
  final camp = site.camps.first;

  final redPair = await _patientVisit(
    store,
    seq,
    now: now,
    site: site.id,
    camp: camp,
    nameAr: _redName(site.id).$1,
    nameEn: _redName(site.id).$2,
    gender: 'Male',
    age: 2,
    phone: '09120011${site.code.substring(0, 2)}',
    temperature: 40.1,
    bloodPressure: null,
    weight: 7.2,
    height: 80,
    muac: 11.2,
    symptoms: const ['fever', 'chills', 'headache'],
    danger: const [],
    status: 'waiting',
    ago: 0,
    hour: 8,
  );
  // A previous episode so the doctor sees history on the critical child.
  await _visitOnly(
    store,
    seq,
    now: now,
    patientId: redPair.patient.id,
    site: site.id,
    age: 2,
    gender: 'Male',
    ago: 12,
    hour: 10,
    temperature: 37.2,
    status: 'done',
    diagnosis: 'Diarrhea',
    icd: 'A09',
    treatment: 'ORS and zinc, resolved.',
  );

  await _patientVisit(
    store,
    seq,
    now: now,
    site: site.id,
    camp: site.camps.last,
    nameAr: _yellowName(site.id).$1,
    nameEn: _yellowName(site.id).$2,
    gender: 'Female',
    age: 3,
    temperature: 38.3,
    weight: 11,
    height: 92,
    muac: 12.8,
    symptoms: const ['diarrhea', 'vomiting'],
    status: 'waiting',
    ago: 0,
    hour: 8,
    minute: 40,
  );

  await _patientVisit(
    store,
    seq,
    now: now,
    site: site.id,
    camp: camp,
    nameAr: _greenName(site.id).$1,
    nameEn: _greenName(site.id).$2,
    gender: 'Male',
    age: 34,
    phone: '09230022${seq.patients[site.id]}',
    temperature: 36.7,
    bloodPressure: '122/78',
    weight: 68,
    height: 172,
    symptoms: const ['headache'],
    status: 'waiting',
    ago: 0,
    hour: 9,
  );

  final pendingDrug = drugByKey('AMOX')!;
  await _patientVisit(
    store,
    seq,
    now: now,
    site: site.id,
    camp: camp,
    nameAr: _rxName(site.id).$1,
    nameEn: _rxName(site.id).$2,
    gender: 'Female',
    age: 4,
    temperature: 38.6,
    weight: 14,
    height: 98,
    muac: 13.4,
    symptoms: const ['cough', 'fast_breathing', 'fever'],
    status: 'consulted',
    ago: 0,
    hour: 9,
    minute: 30,
    diagnosis: 'Pneumonia',
    icd: 'J18.9',
    treatment: 'Amoxicillin per the IMCI weight-band chart for 5 days. Review tomorrow.',
    doctorId: _userId('Doctor', site.id),
    prescriptions: [
      RxLine(
        drugId: stockId(site.id, 'AMOX'),
        drugName: pendingDrug.en,
        quantity: 15,
        dose: 'IMCI weight band, twice daily for 5 days',
        dispensed: false,
      ),
    ],
    labs: const [LabReq(testType: 'Malaria', status: 'pending')],
  );

  final notifiedPair = await _patientVisit(
    store,
    seq,
    now: now,
    site: site.id,
    camp: camp,
    nameAr: _labName(site.id).$1,
    nameEn: _labName(site.id).$2,
    gender: 'Male',
    age: 9,
    temperature: 38.8,
    weight: 24,
    height: 128,
    symptoms: const ['fever', 'chills'],
    status: 'consulted',
    ago: 0,
    hour: 10,
    diagnosis: 'Malaria',
    icd: 'B50.9',
    treatment: 'Awaiting RDT confirmation before the second dose.',
    doctorId: _userId('Doctor', site.id),
    labs: const [LabReq(testType: 'Malaria', status: 'done')],
  );
  final lab = LabResult(
    id: 'LAB-${notifiedPair.visit.id}',
    visitId: notifiedPair.visit.id,
    testType: 'Malaria',
    result: 'Positive',
    unit: 'RDT',
    labTech: _userId('Lab', site.id),
    notified: true,
    acknowledged: false,
    notes: null,
    createdAt: DateTime(now.year, now.month, now.day, 10, 20),
  );
  await seedInsert(store, 'lab_results', lab.toMap());

  final donePair = await _patientVisit(
    store,
    seq,
    now: now,
    site: site.id,
    camp: camp,
    nameAr: _doneName(site.id).$1,
    nameEn: _doneName(site.id).$2,
    gender: 'Female',
    age: 26,
    temperature: 37.1,
    bloodPressure: '118/76',
    weight: 59,
    height: 162,
    symptoms: const ['headache'],
    status: 'done',
    ago: 0,
    hour: 7,
    minute: 50,
    diagnosis: 'Fever unspecified',
    icd: 'R50.9',
    treatment: 'Paracetamol and fluids. No danger signs.',
    doctorId: _userId('Doctor', site.id),
    prescriptions: [
      RxLine(
        drugId: stockId(site.id, 'PARA'),
        drugName: 'Paracetamol 500mg',
        quantity: 8,
        dose: '1 tablet every 8 hours',
        dispensed: true,
      ),
    ],
  );
  await seedInsert(store, 
    'pharmacy_dispensing',
    DispenseRec(
      id: 'DISP-TODAY-${site.code}',
      visitId: donePair.visit.id,
      drugId: stockId(site.id, 'PARA'),
      quantity: 8,
      dose: '1 tablet every 8 hours',
      dispensedBy: _userId('Pharmacist', site.id),
      dispensedAt: DateTime(now.year, now.month, now.day, 8, 5),
    ).toMap(),
  );

  await seedInsert(store, 
    'referrals',
    ReferralRec(
      id: 'REF-${site.code}-1',
      visitId: redPair.visit.id,
      hospitalName: site.hospital,
      reason: 'High fever and SAM in a child. Review at hospital if he deteriorates.',
      status: 'Pending',
      createdAt: DateTime(now.year, now.month, now.day, 8, 15),
      updatedAt: DateTime(now.year, now.month, now.day, 8, 15),
    ).toMap(),
  );
}

Future<void> _history(HopeStore store, DateTime now, _Seq seq) async {
  for (var ago = 1; ago <= 16; ago++) {
    final malariaCount = ago <= 2 ? 3 : 1;
    for (var n = 0; n < malariaCount; n++) {
      await _patientVisit(
        store,
        seq,
        now: now,
        site: 'El Fasher',
        camp: n.isEven ? 'Zamzam' : 'Abu Shouk',
        nameAr: 'حالة ملاريا $ago-$n',
        nameEn: 'Malaria case $ago-$n',
        gender: n.isEven ? 'Male' : 'Female',
        age: 7 + ((ago + n) % 28),
        temperature: 38.7,
        symptoms: const ['fever', 'chills'],
        status: 'done',
        ago: ago,
        hour: 9 + n,
        diagnosis: 'Malaria',
        icd: 'B50.9',
        treatment: 'Artemether-lumefantrine per weight band.',
        doctorId: _userId('Doctor', 'El Fasher'),
      );
    }
    await _patientVisit(
      store,
      seq,
      now: now,
      site: 'Tawila',
      camp: 'Tawila',
      nameAr: 'حالة إسهال $ago',
      nameEn: 'Diarrhea case $ago',
      gender: 'Female',
      age: 4 + (ago % 20),
      temperature: 37.4,
      symptoms: const ['diarrhea'],
      status: 'done',
      ago: ago,
      hour: 11,
      diagnosis: 'Diarrhea',
      icd: 'A09',
      treatment: 'ORS and zinc.',
      doctorId: _userId('Doctor', 'Tawila'),
    );
    await _patientVisit(
      store,
      seq,
      now: now,
      site: 'Nyala',
      camp: 'Kalma',
      nameAr: 'حالة التهاب رئوي $ago',
      nameEn: 'Pneumonia case $ago',
      gender: 'Male',
      age: 2 + (ago % 6),
      temperature: 38.2,
      symptoms: const ['cough', 'fast_breathing'],
      status: 'done',
      ago: ago,
      hour: 12,
      diagnosis: 'Pneumonia',
      icd: 'J18.9',
      treatment: 'Amoxicillin per IMCI chart.',
      doctorId: _userId('Doctor', 'Nyala'),
    );
  }
}

Future<_Pair> _patientVisit(
  HopeStore store,
  _Seq seq, {
  required DateTime now,
  required String site,
  required String camp,
  required String nameAr,
  required String nameEn,
  required String gender,
  required int age,
  required String status,
  required int ago,
  required int hour,
  String? phone,
  double? temperature,
  String? bloodPressure,
  double? weight,
  double? height,
  double? muac,
  List<String> symptoms = const [],
  List<String> danger = const [],
  int minute = 5,
  String? diagnosis,
  String? icd,
  String? treatment,
  String? doctorId,
  List<RxLine> prescriptions = const [],
  List<LabReq> labs = const [],
}) async {
  final created = await _createPatientVisit(
    store,
    seq,
    now: now,
    site: site,
    camp: camp,
    nameAr: nameAr,
    nameEn: nameEn,
    gender: gender,
    age: age,
    phone: phone,
    temperature: temperature,
    bloodPressure: bloodPressure,
    weight: weight,
    height: height,
    muac: muac,
    symptoms: symptoms,
    danger: danger,
    status: status,
    ago: ago,
    hour: hour,
    minute: minute,
    diagnosis: diagnosis,
    icd: icd,
    treatment: treatment,
    doctorId: doctorId,
    prescriptions: prescriptions,
    labs: labs,
  );
  return created;
}

class _Pair {
  const _Pair(this.patient, this.visit);
  final Patient patient;
  final VisitRec visit;
}

Future<_Pair> _createPatientVisit(
  HopeStore store,
  _Seq seq, {
  required DateTime now,
  required String site,
  required String camp,
  required String nameAr,
  required String nameEn,
  required String gender,
  required int age,
  required String status,
  required int ago,
  required int hour,
  String? phone,
  double? temperature,
  String? bloodPressure,
  double? weight,
  double? height,
  double? muac,
  List<String> symptoms = const [],
  List<String> danger = const [],
  int minute = 5,
  String? diagnosis,
  String? icd,
  String? treatment,
  String? doctorId,
  List<RxLine> prescriptions = const [],
  List<LabReq> labs = const [],
}) async {
  final code = siteCode(site);
  final n = (seq.patients[site] ?? 0) + 1;
  seq.patients[site] = n;
  final id = 'HCS-$code-${n.toString().padLeft(4, '0')}';
  final when = DateTime(now.year, now.month, now.day, hour, minute).subtract(Duration(days: ago));
  final patient = Patient(
    id: id,
    qrCode: 'HCS|$id|$nameEn|$site',
    fullName: nameAr,
    fullNameEn: nameEn,
    age: age,
    ageMonths: age < 2 ? age * 12 + 6 : null,
    gender: gender,
    phone: phone,
    location: site,
    campName: camp,
    photoUrl: null,
    createdAt: when,
    createdBy: _userId('Nurse', site),
    updatedAt: when,
  );
  await seedInsert(store, 'patients', patient.toMap());
  final visit = await _visitOnly(
    store,
    seq,
    now: now,
    patientId: id,
    site: site,
    age: age,
    gender: gender,
    ago: ago,
    hour: hour,
    minute: minute,
    temperature: temperature,
    bloodPressure: bloodPressure,
    weight: weight,
    height: height,
    muac: muac,
    symptoms: symptoms,
    danger: danger,
    status: status,
    diagnosis: diagnosis,
    icd: icd,
    treatment: treatment,
    doctorId: doctorId,
    prescriptions: prescriptions,
    labs: labs,
  );
  return _Pair(patient, visit);
}

Future<VisitRec> _visitOnly(
  HopeStore store,
  _Seq seq, {
  required DateTime now,
  required String patientId,
  required String site,
  required int age,
  required String gender,
  required int ago,
  required int hour,
  required String status,
  int minute = 0,
  double? temperature,
  String? bloodPressure,
  double? weight,
  double? height,
  double? muac,
  List<String> symptoms = const [],
  List<String> danger = const [],
  String? diagnosis,
  String? icd,
  String? treatment,
  String? doctorId,
  List<RxLine> prescriptions = const [],
  List<LabReq> labs = const [],
}) async {
  final when = DateTime(now.year, now.month, now.day, hour, minute).subtract(Duration(days: ago));
  final triage = evaluateTriage(VitalsInput(
    temperatureC: temperature,
    bloodPressure: bloodPressure,
    muacCm: muac,
    ageYears: age,
    dangerSigns: danger,
  ));
  final id = 'VIS-${(++seq.visits).toString().padLeft(4, '0')}';
  final visit = VisitRec(
    id: id,
    patientId: patientId,
    site: site,
    visitDate: localDate(when),
    temperature: temperature,
    bloodPressure: bloodPressure,
    weight: weight,
    height: height,
    muac: muac,
    symptoms: symptoms,
    dangerSigns: danger,
    triageScore: triage.score,
    triageColor: triage.color,
    diagnosis: diagnosis,
    icd10Code: icd,
    treatment: treatment,
    prescriptions: prescriptions,
    labRequests: labs,
    doctorId: doctorId,
    notes: null,
    status: status,
    createdAt: when,
    updatedAt: when,
  );
  await seedInsert(store, 'visits', visit.toMap());
  if (age < 5 && (muac != null || (weight != null && height != null))) {
    final assessment = assessNutrition(
      muacCm: muac,
      weightKg: weight,
      heightCm: height,
      ageYears: age,
      gender: gender,
    );
    final nutrition = NutritionRec(
      id: 'NUT-$id',
      visitId: id,
      muac: assessment.muacCm ?? muac,
      weightKg: weight,
      heightCm: height,
      oedema: false,
      whz: assessment.whz,
      bmiz: assessment.bmiz,
      bmi: assessment.bmi,
      status: assessment.statusStored,
      referToOtp: assessment.referToOtp,
      referToSfp: assessment.referToSfp,
      needsInpatient: assessment.needsInpatient,
      notes: assessment.notesEn.join(' '),
      createdAt: when,
    );
    await seedInsert(store, 'nutrition', nutrition.toMap());
  }
  return visit;
}

String _userId(String role, String site) {
  if (role == 'Admin') return 'user-admin';
  if (role == 'Viewer') return 'user-viewer';
  return 'user-${role.toLowerCase()}-${siteCode(site).toLowerCase()}';
}

String _username(String role, String site) {
  final short = switch (role) {
    'Pharmacist' => 'pharmacy',
    'Lab' => 'lab',
    'Doctor' => 'doctor',
    'Nurse' => 'nurse',
    _ => role.toLowerCase(),
  };
  return '$short.${siteCode(site).toLowerCase()}';
}

(String, String) _redName(String site) => switch (site) {
      'Tawila' => ('آدم حسن محمد', 'Adam Hassan Mohammed'),
      'El Fasher' => ('عبد الله إسحاق موسى', 'Abdalla Ishag Musa'),
      'El Geneina' => ('يوسف هارون آدم', 'Yousif Haroun Adam'),
      'Zalingei' => ('إسحاق علي أبكر', 'Ishag Ali Abakar'),
      _ => ('نور الدين عبد الرحمن', 'Nouraldin Abdelrahman'),
    };

(String, String) _yellowName(String site) => switch (site) {
      'Tawila' => ('حواء عبد الرحمن', 'Hawwa Abdelrahman'),
      'El Fasher' => ('خديجة حسن عمر', 'Khadija Hassan Omar'),
      'El Geneina' => ('فاطمة آدم داؤود', 'Fatima Adam Daoud'),
      'Zalingei' => ('زهرة حسين', 'Zahra Hussein'),
      _ => ('سعدية عثمان', 'Saadia Osman'),
    };

(String, String) _greenName(String site) => switch (site) {
      'Tawila' => ('محمد إبراهيم عبد الله', 'Mohammed Ibrahim Abdalla'),
      'El Fasher' => ('عمر سليمان آدم', 'Omar Suleiman Adam'),
      'El Geneina' => ('هارون موسى إسحاق', 'Haroun Musa Ishag'),
      'Zalingei' => ('آدم الشريف محمد', 'Adam El Sharif Mohammed'),
      _ => ('خالد محمد أحمد', 'Khalid Mohammed Ahmed'),
    };

(String, String) _rxName(String site) => switch (site) {
      'Tawila' => ('مريم عبد الكريم', 'Mariam Abdelkarim'),
      'El Fasher' => ('آمنة يوسف', 'Amna Yousif'),
      'El Geneina' => ('حليمة إبراهيم', 'Halima Ibrahim'),
      'Zalingei' => ('فاطنة علي', 'Fatna Ali'),
      _ => ('ليلى آدم', 'Layla Adam'),
    };

(String, String) _labName(String site) => switch (site) {
      'Tawila' => ('إدريس آدم حسن', 'Idris Adam Hassan'),
      'El Fasher' => ('جبريل محمد', 'Jibril Mohammed'),
      'El Geneina' => ('عبد الكريم يوسف', 'Abdelkarim Yousif'),
      'Zalingei' => ('مصطفى إسحاق', 'Mustafa Ishag'),
      _ => ('ياسر عثمان', 'Yasser Osman'),
    };

(String, String) _doneName(String site) => switch (site) {
      'Tawila' => ('زينب علي موسى', 'Zeinab Ali Musa'),
      'El Fasher' => ('حنان عبد الله', 'Hanan Abdalla'),
      'El Geneina' => ('سارة أبكر', 'Sara Abakar'),
      'Zalingei' => ('أم كلثوم آدم', 'Umm Kulthum Adam'),
      _ => ('هدى محمد', 'Huda Mohammed'),
    };

class _Seq {
  final Map<String, int> patients = {};
  int visits = 0;
}

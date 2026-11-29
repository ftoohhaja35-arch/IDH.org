import 'dart:convert';

import '../data/format.dart';
import 'medical.dart';
import 'settings.dart';

class RxLine {
  const RxLine({
    required this.drugId,
    required this.drugName,
    required this.quantity,
    required this.dose,
    required this.dispensed,
  });

  final String drugId;
  final String drugName;
  final int quantity;
  final String dose;
  final bool dispensed;

  RxLine copyWith({bool? dispensed, int? quantity, String? dose}) {
    return RxLine(
      drugId: drugId,
      drugName: drugName,
      quantity: quantity ?? this.quantity,
      dose: dose ?? this.dose,
      dispensed: dispensed ?? this.dispensed,
    );
  }

  Map<String, Object?> toJson() => {
        'drug_id': drugId,
        'drug_name': drugName,
        'quantity': quantity,
        'dose': dose,
        'dispensed': dispensed,
      };

  factory RxLine.fromJson(Map<String, Object?> json) {
    return RxLine(
      drugId: asString(json['drug_id']) ?? '',
      drugName: asString(json['drug_name']) ?? '',
      quantity: asInt(json['quantity']) ?? 0,
      dose: asString(json['dose']) ?? '',
      dispensed: asBool(json['dispensed']),
    );
  }
}

class LabReq {
  const LabReq({required this.testType, required this.status});

  final String testType;
  final String status;

  LabReq copyWith({String? status}) => LabReq(testType: testType, status: status ?? this.status);

  Map<String, Object?> toJson() => {'test_type': testType, 'status': status};

  factory LabReq.fromJson(Map<String, Object?> json) {
    return LabReq(
      testType: asString(json['test_type']) ?? '',
      status: asString(json['status']) ?? 'pending',
    );
  }
}

List<RxLine> decodeRx(Object? raw) => _decodeList(raw, RxLine.fromJson);
List<LabReq> decodeLabs(Object? raw) => _decodeList(raw, LabReq.fromJson);

List<T> _decodeList<T>(Object? raw, T Function(Map<String, Object?>) build) {
  if (raw == null) return const [];
  try {
    final decoded = raw is String ? jsonDecode(raw) : raw;
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map>()
        .map((e) => build(e.map((k, v) => MapEntry(k.toString(), v))))
        .toList();
  } catch (_) {
    return const [];
  }
}

String encodeRx(List<RxLine> lines) => jsonEncode(lines.map((e) => e.toJson()).toList());
String encodeLabs(List<LabReq> lines) => jsonEncode(lines.map((e) => e.toJson()).toList());

class Patient {
  const Patient({
    required this.id,
    required this.qrCode,
    required this.fullName,
    required this.fullNameEn,
    required this.age,
    required this.ageMonths,
    required this.gender,
    required this.phone,
    required this.location,
    required this.campName,
    required this.photoUrl,
    required this.createdAt,
    required this.createdBy,
    required this.updatedAt,
  });

  final String id;
  final String qrCode;
  final String fullName;
  final String fullNameEn;
  final int? age;
  final int? ageMonths;
  final String? gender;
  final String? phone;
  final String? location;
  final String? campName;
  final String? photoUrl;
  final DateTime? createdAt;
  final String? createdBy;
  final DateTime? updatedAt;

  bool get isUnderFive {
    if (ageMonths != null) return ageMonths! < 60;
    if (age != null) return age! < 5;
    return false;
  }

  String displayName(bool arabic) {
    if (arabic) return fullName.isEmpty ? fullNameEn : fullName;
    return fullNameEn.isEmpty ? fullName : fullNameEn;
  }

  String ageLabel(bool arabic) {
    if (ageMonths != null && (age == null || age == 0 || ageMonths! < 24)) {
      return arabic ? '$ageMonths شهر' : '$ageMonths mo';
    }
    if (age == null) return '—';
    return arabic ? '$age سنة' : '$age y';
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'qr_code': qrCode,
        'full_name': fullName,
        'full_name_en': fullNameEn,
        'age': age,
        'age_months': ageMonths,
        'gender': gender,
        'phone': phone,
        'location': location,
        'camp_name': campName,
        'photo_url': photoUrl,
        'created_at': createdAt == null ? null : timestampIso(createdAt!),
        'created_by': createdBy,
        'updated_at': updatedAt == null ? null : timestampIso(updatedAt!),
      };

  factory Patient.fromMap(Map<String, Object?> map) {
    return Patient(
      id: asString(map['id']) ?? '',
      qrCode: asString(map['qr_code']) ?? '',
      fullName: asString(map['full_name']) ?? '',
      fullNameEn: asString(map['full_name_en']) ?? asString(map['full_name']) ?? '',
      age: asInt(map['age']),
      ageMonths: asInt(map['age_months']),
      gender: asString(map['gender']),
      phone: asString(map['phone']),
      location: asString(map['location']),
      campName: asString(map['camp_name']),
      photoUrl: asString(map['photo_url']),
      createdAt: parseTimestamp(map['created_at']),
      createdBy: asString(map['created_by']),
      updatedAt: parseTimestamp(map['updated_at']),
    );
  }
}

class VisitRec {
  const VisitRec({
    required this.id,
    required this.patientId,
    required this.site,
    required this.visitDate,
    required this.temperature,
    required this.bloodPressure,
    required this.weight,
    required this.height,
    required this.muac,
    required this.symptoms,
    required this.dangerSigns,
    required this.triageScore,
    required this.triageColor,
    required this.diagnosis,
    required this.icd10Code,
    required this.treatment,
    required this.prescriptions,
    required this.labRequests,
    required this.doctorId,
    required this.notes,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String patientId;
  final String site;
  final String visitDate;
  final double? temperature;
  final String? bloodPressure;
  final double? weight;
  final double? height;
  final double? muac;
  final List<String> symptoms;
  final List<String> dangerSigns;
  final int? triageScore;
  final String? triageColor;
  final String? diagnosis;
  final String? icd10Code;
  final String? treatment;
  final List<RxLine> prescriptions;
  final List<LabReq> labRequests;
  final String? doctorId;
  final String? notes;
  final String status;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get hasUndispensed => prescriptions.any((line) => !line.dispensed && line.quantity > 0);
  bool get hasPendingLab => labRequests.any((line) => line.status != 'done');

  Map<String, Object?> toMap() => {
        'id': id,
        'patient_id': patientId,
        'site': site,
        'visit_date': visitDate,
        'temperature': temperature,
        'blood_pressure': bloodPressure,
        'weight': weight,
        'height': height,
        'muac': muac,
        'symptoms': encodeStringList(symptoms),
        'danger_signs': encodeStringList(dangerSigns),
        'triage_score': triageScore,
        'triage_color': triageColor,
        'diagnosis': diagnosis,
        'icd10_code': icd10Code,
        'treatment': treatment,
        'prescription': encodeRx(prescriptions),
        'lab_requests': encodeLabs(labRequests),
        'doctor_id': doctorId,
        'notes': notes,
        'status': status,
        'created_at': createdAt == null ? null : timestampIso(createdAt!),
        'updated_at': updatedAt == null ? null : timestampIso(updatedAt!),
      };

  factory VisitRec.fromMap(Map<String, Object?> map) {
    return VisitRec(
      id: asString(map['id']) ?? '',
      patientId: asString(map['patient_id']) ?? '',
      site: asString(map['site']) ?? '',
      visitDate: asString(map['visit_date']) ?? '',
      temperature: asDouble(map['temperature']),
      bloodPressure: asString(map['blood_pressure']),
      weight: asDouble(map['weight']),
      height: asDouble(map['height']),
      muac: asDouble(map['muac']),
      symptoms: asStringList(map['symptoms']),
      dangerSigns: asStringList(map['danger_signs']),
      triageScore: asInt(map['triage_score']),
      triageColor: asString(map['triage_color']),
      diagnosis: asString(map['diagnosis']),
      icd10Code: asString(map['icd10_code']),
      treatment: asString(map['treatment']),
      prescriptions: decodeRx(map['prescription']),
      labRequests: decodeLabs(map['lab_requests']),
      doctorId: asString(map['doctor_id']),
      notes: asString(map['notes']),
      status: asString(map['status']) ?? 'waiting',
      createdAt: parseTimestamp(map['created_at']),
      updatedAt: parseTimestamp(map['updated_at']),
    );
  }
}

class LabResult {
  const LabResult({
    required this.id,
    required this.visitId,
    required this.testType,
    required this.result,
    required this.unit,
    required this.labTech,
    required this.notified,
    required this.acknowledged,
    required this.notes,
    required this.createdAt,
  });

  final String id;
  final String visitId;
  final String testType;
  final String result;
  final String? unit;
  final String? labTech;
  final bool notified;
  final bool acknowledged;
  final String? notes;
  final DateTime? createdAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'visit_id': visitId,
        'test_type': testType,
        'result': result,
        'unit': unit,
        'lab_tech': labTech,
        'notified': boolInt(notified),
        'acknowledged': boolInt(acknowledged),
        'notes': notes,
        'created_at': createdAt == null ? null : timestampIso(createdAt!),
      };

  factory LabResult.fromMap(Map<String, Object?> map) {
    return LabResult(
      id: asString(map['id']) ?? '',
      visitId: asString(map['visit_id']) ?? '',
      testType: asString(map['test_type']) ?? '',
      result: asString(map['result']) ?? '',
      unit: asString(map['unit']),
      labTech: asString(map['lab_tech']),
      notified: asBool(map['notified']),
      acknowledged: asBool(map['acknowledged']),
      notes: asString(map['notes']),
      createdAt: parseTimestamp(map['created_at']),
    );
  }
}

class StockItem {
  const StockItem({
    required this.id,
    required this.drugName,
    required this.quantityIn,
    required this.quantityOut,
    required this.expiryDate,
    required this.site,
    required this.unit,
    required this.minLevel,
    required this.batchNumber,
    required this.updatedAt,
  });

  final String id;
  final String drugName;
  final int quantityIn;
  final int quantityOut;
  final String? expiryDate;
  final String? site;
  final String? unit;
  final int minLevel;
  final String? batchNumber;
  final DateTime? updatedAt;

  int get available => quantityIn - quantityOut;

  Map<String, Object?> toMap() => {
        'id': id,
        'drug_name': drugName,
        'quantity_in': quantityIn,
        'quantity_out': quantityOut,
        'quantity_available': available,
        'expiry_date': expiryDate,
        'site': site,
        'unit': unit,
        'min_level': minLevel,
        'batch_number': batchNumber,
        'updated_at': updatedAt == null ? null : timestampIso(updatedAt!),
      };

  factory StockItem.fromMap(Map<String, Object?> map) {
    return StockItem(
      id: asString(map['id']) ?? '',
      drugName: asString(map['drug_name']) ?? '',
      quantityIn: asInt(map['quantity_in']) ?? 0,
      quantityOut: asInt(map['quantity_out']) ?? 0,
      expiryDate: asString(map['expiry_date']),
      site: asString(map['site']),
      unit: asString(map['unit']),
      minLevel: asInt(map['min_level']) ?? 0,
      batchNumber: asString(map['batch_number']),
      updatedAt: parseTimestamp(map['updated_at']),
    );
  }
}

class DispenseRec {
  const DispenseRec({
    required this.id,
    required this.visitId,
    required this.drugId,
    required this.quantity,
    required this.dose,
    required this.dispensedBy,
    required this.dispensedAt,
  });

  final String id;
  final String? visitId;
  final String? drugId;
  final int quantity;
  final String? dose;
  final String? dispensedBy;
  final DateTime? dispensedAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'visit_id': visitId,
        'drug_id': drugId,
        'quantity': quantity,
        'dose': dose,
        'dispensed_by': dispensedBy,
        'dispensed_at': dispensedAt == null ? null : timestampIso(dispensedAt!),
      };

  factory DispenseRec.fromMap(Map<String, Object?> map) {
    return DispenseRec(
      id: asString(map['id']) ?? '',
      visitId: asString(map['visit_id']),
      drugId: asString(map['drug_id']),
      quantity: asInt(map['quantity']) ?? 0,
      dose: asString(map['dose']),
      dispensedBy: asString(map['dispensed_by']),
      dispensedAt: parseTimestamp(map['dispensed_at']),
    );
  }
}

class NutritionRec {
  const NutritionRec({
    required this.id,
    required this.visitId,
    required this.muac,
    required this.weightKg,
    required this.heightCm,
    required this.oedema,
    required this.whz,
    required this.bmiz,
    required this.bmi,
    required this.status,
    required this.referToOtp,
    required this.referToSfp,
    required this.needsInpatient,
    required this.notes,
    required this.createdAt,
  });

  final String id;
  final String? visitId;
  final double? muac;
  final double? weightKg;
  final double? heightCm;
  final bool oedema;
  final double? whz;
  final double? bmiz;
  final double? bmi;
  final String status;
  final bool referToOtp;
  final bool referToSfp;
  final bool needsInpatient;
  final String? notes;
  final DateTime? createdAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'visit_id': visitId,
        'muac': muac,
        'weight_kg': weightKg,
        'height_cm': heightCm,
        'oedema': boolInt(oedema),
        'whz': whz,
        'bmiz': bmiz,
        'bmi': bmi,
        'nutrition_status': status,
        'referred_to_otp': boolInt(referToOtp),
        'referred_to_sfp': boolInt(referToSfp),
        'needs_inpatient': boolInt(needsInpatient),
        'notes': notes,
        'created_at': createdAt == null ? null : timestampIso(createdAt!),
      };

  factory NutritionRec.fromMap(Map<String, Object?> map) {
    return NutritionRec(
      id: asString(map['id']) ?? '',
      visitId: asString(map['visit_id']),
      muac: asDouble(map['muac']),
      weightKg: asDouble(map['weight_kg']),
      heightCm: asDouble(map['height_cm']),
      oedema: asBool(map['oedema']),
      whz: asDouble(map['whz']),
      bmiz: asDouble(map['bmiz']),
      bmi: asDouble(map['bmi']),
      status: asString(map['nutrition_status']) ?? 'Unknown',
      referToOtp: asBool(map['referred_to_otp']),
      referToSfp: asBool(map['referred_to_sfp']),
      needsInpatient: asBool(map['needs_inpatient']),
      notes: asString(map['notes']),
      createdAt: parseTimestamp(map['created_at']),
    );
  }
}

class ReferralRec {
  const ReferralRec({
    required this.id,
    required this.visitId,
    required this.hospitalName,
    required this.reason,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String? visitId;
  final String hospitalName;
  final String reason;
  final String status;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'visit_id': visitId,
        'hospital_name': hospitalName,
        'reason': reason,
        'status': status,
        'created_at': createdAt == null ? null : timestampIso(createdAt!),
        'updated_at': updatedAt == null ? null : timestampIso(updatedAt!),
      };

  factory ReferralRec.fromMap(Map<String, Object?> map) {
    return ReferralRec(
      id: asString(map['id']) ?? '',
      visitId: asString(map['visit_id']),
      hospitalName: asString(map['hospital_name']) ?? '',
      reason: asString(map['reason']) ?? '',
      status: asString(map['status']) ?? 'Pending',
      createdAt: parseTimestamp(map['created_at']),
      updatedAt: parseTimestamp(map['updated_at']),
    );
  }
}

class AppUser {
  const AppUser({
    required this.id,
    required this.fullName,
    required this.fullNameEn,
    required this.role,
    required this.site,
    required this.username,
    required this.passwordHash,
    required this.passwordSalt,
    required this.active,
    this.organizationId,
  });

  final String id;
  final String fullName;
  final String fullNameEn;
  final String role;
  final String site;
  final String username;
  final String passwordHash;
  final String passwordSalt;
  final bool active;
  final String? organizationId;

  String displayName(bool arabic) => arabic ? fullName : (fullNameEn.isEmpty ? fullName : fullNameEn);

  Map<String, Object?> toMap() => {
        'id': id,
        'full_name': fullName,
        'full_name_en': fullNameEn,
        'role': role,
        'site': site,
        'username': username,
        'password_hash': passwordHash,
        'password_salt': passwordSalt,
        'active': boolInt(active),
        'organization_id': organizationId,
      };

  factory AppUser.fromMap(Map<String, Object?> map) {
    return AppUser(
      id: asString(map['id']) ?? '',
      fullName: asString(map['full_name']) ?? '',
      fullNameEn: asString(map['full_name_en']) ?? '',
      role: asString(map['role']) ?? '',
      site: asString(map['site']) ?? '',
      username: asString(map['username']) ?? '',
      passwordHash: asString(map['password_hash']) ?? '',
      passwordSalt: asString(map['password_salt']) ?? '',
      active: map['active'] == null ? true : asBool(map['active']),
      organizationId: asString(map['organization_id']),
    );
  }
}

class CaravanSnapshot {
  const CaravanSnapshot({
    required this.patients,
    required this.visits,
    required this.labs,
    required this.stock,
    required this.dispenses,
    required this.nutrition,
    required this.referrals,
    required this.users,
    required this.organizations,
    required this.settings,
    required this.financialRecords,
    required this.directives,
    required this.medicalReports,
    required this.pendingSync,
    this.stuckSync = 0,
  });

  final List<Patient> patients;
  final List<VisitRec> visits;
  final List<LabResult> labs;
  final List<StockItem> stock;
  final List<DispenseRec> dispenses;
  final List<NutritionRec> nutrition;
  final List<ReferralRec> referrals;
  final List<AppUser> users;
  final List<Organization> organizations;
  final SystemSettings settings;
  final List<FinancialRecord> financialRecords;
  final List<MedicalDirective> directives;
  final List<MedicalReport> medicalReports;
  final int pendingSync;
  final int stuckSync;
}

import 'dart:math' as math;

import 'who_lms_tables.dart';

/// Nutrition classification used by the caravan.
///
/// Cut-offs follow WHO/UNICEF CMAM practice:
/// * SAM — MUAC < 11.5 cm, or WHZ/BMIZ ≤ −3, or nutritional oedema
/// * MAM — MUAC 11.5–<12.5 cm, or WHZ/BMIZ ≤ −2 and > −3
/// * Normal — MUAC ≥ 12.5 cm and z-score > −2
enum NutritionClass { normal, mam, sam, unknown }

/// Result of one nutrition assessment.
///
/// OTP (outpatient therapeutic programme) is flagged only for uncomplicated
/// SAM. Oedema is treated as complicated SAM and flagged for inpatient /
/// stabilisation care instead of starting RUTF in the caravan.
class NutritionAssessment {
  const NutritionAssessment({
    required this.status,
    required this.muacCm,
    required this.muacStatus,
    required this.whz,
    required this.whzStatus,
    required this.bmi,
    required this.bmiz,
    required this.bmizStatus,
    required this.referToOtp,
    required this.referToSfp,
    required this.needsInpatient,
    required this.usedAgeMidpoint,
    required this.notesEn,
    required this.notesAr,
  });

  final NutritionClass status;
  final double? muacCm;
  final NutritionClass? muacStatus;
  final double? whz;
  final NutritionClass? whzStatus;
  final double? bmi;
  final double? bmiz;
  final NutritionClass? bmizStatus;
  final bool referToOtp;
  final bool referToSfp;
  final bool needsInpatient;

  /// True when only whole years were known and BMI-for-age used the mid-year month.
  final bool usedAgeMidpoint;
  final List<String> notesEn;
  final List<String> notesAr;

  String get statusEn => switch (status) {
        NutritionClass.sam => 'SAM',
        NutritionClass.mam => 'MAM',
        NutritionClass.normal => 'Normal',
        NutritionClass.unknown => 'Unknown',
      };

  String get statusAr => switch (status) {
        NutritionClass.sam => 'سوء تغذية شديد',
        NutritionClass.mam => 'سوء تغذية متوسط',
        NutritionClass.normal => 'طبيعي',
        NutritionClass.unknown => 'غير محسوب',
      };

  /// Value stored in nutrition.nutrition_status.
  String get statusStored => switch (status) {
        NutritionClass.sam => 'SAM',
        NutritionClass.mam => 'MAM',
        NutritionClass.normal => 'Normal',
        NutritionClass.unknown => 'Unknown',
      };
}

/// MUAC entered in millimetres (a value above 40) is converted to centimetres.
double normalizeMuacCm(double raw) {
  if (raw > 40) return raw / 10.0;
  return raw;
}

/// MUAC cut-offs for children 6–59 months.
///
/// 11.5 cm is MAM (the SAM cut-off is strictly below 11.5).
/// 12.5 cm is Normal (the MAM band is 11.5 inclusive to 12.5 exclusive).
NutritionClass classifyMuac(double muacCm) {
  final cm = normalizeMuacCm(muacCm);
  if (cm < 11.5) return NutritionClass.sam;
  if (cm < 12.5) return NutritionClass.mam;
  return NutritionClass.normal;
}

NutritionClass classifyZScore(double z) {
  if (z <= -3) return NutritionClass.sam;
  if (z <= -2) return NutritionClass.mam;
  return NutritionClass.normal;
}

NutritionClass worstStatus(Iterable<NutritionClass> items) {
  var any = false;
  var sam = false;
  var mam = false;
  for (final item in items) {
    any = true;
    if (item == NutritionClass.sam) sam = true;
    if (item == NutritionClass.mam) mam = true;
  }
  if (!any) return NutritionClass.unknown;
  if (sam) return NutritionClass.sam;
  if (mam) return NutritionClass.mam;
  return NutritionClass.normal;
}

/// WHO LMS z-score, with the restricted tail used by WHO Anthro outside ±3 SD.
double? whoZScore(double measurement, LmsRow row) {
  if (measurement <= 0 || row.m <= 0 || row.s <= 0) return null;
  final l = row.l;
  final m = row.m;
  final s = row.s;
  double z;
  if (l.abs() < 1e-7) {
    z = math.log(measurement / m) / s;
  } else {
    final ratio = measurement / m;
    if (ratio <= 0) return null;
    final powered = math.pow(ratio, l).toDouble();
    if (powered.isNaN) return null;
    z = (powered - 1) / (l * s);
  }
  if (z.isNaN || z.isInfinite) return null;
  if ((z > 3 || z < -3) && l.abs() >= 1e-7) {
    double sdAt(double zv) {
      final base = 1 + l * s * zv;
      if (base <= 0) return double.nan;
      return m * math.pow(base, 1 / l).toDouble();
    }

    if (z > 3) {
      final sd3 = sdAt(3);
      final sd2 = sdAt(2);
      final gap = sd3 - sd2;
      if (!sd3.isNaN && gap.abs() >= 1e-9) {
        z = 3 + (measurement - sd3) / gap;
      }
    } else {
      final sd3 = sdAt(-3);
      final sd2 = sdAt(-2);
      final gap = sd2 - sd3;
      if (!sd3.isNaN && gap.abs() >= 1e-9) {
        z = -3 - ((sd3 - measurement) / gap);
      }
    }
  }
  if (z.isNaN || z.isInfinite) return null;
  return z;
}

/// Linear interpolation of LMS parameters between published nodes.
LmsRow? interpolateLms(List<LmsRow> table, double x) {
  if (table.isEmpty) return null;
  if (x < table.first.x - 0.001 || x > table.last.x + 0.001) return null;
  if (x <= table.first.x) return table.first;
  if (x >= table.last.x) return table.last;
  var lo = 0;
  var hi = table.length - 1;
  while (hi - lo > 1) {
    final mid = (lo + hi) >> 1;
    if (table[mid].x <= x) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  final a = table[lo];
  final b = table[hi];
  final span = b.x - a.x;
  if (span.abs() < 1e-9) return a;
  final t = (x - a.x) / span;
  return LmsRow(
    x,
    a.l + (b.l - a.l) * t,
    a.m + (b.m - a.m) * t,
    a.s + (b.s - a.s) * t,
  );
}

/// Age in whole months.
///
/// When the register only has whole years (the SRS age column), BMI-for-age
/// uses the middle of that year and [NutritionAssessment.usedAgeMidpoint] is set.
int? resolveAgeMonths({int? ageYears, int? ageMonths}) {
  if (ageMonths != null && ageMonths >= 0 && ageMonths <= 228) return ageMonths;
  if (ageYears == null || ageYears < 0 || ageYears > 19) return null;
  return ageYears * 12 + 6;
}

List<LmsRow>? _lengthTable(String? gender) {
  if (gender == 'Male') return whoWflBoys;
  if (gender == 'Female') return whoWflGirls;
  return null;
}

List<LmsRow>? _heightTable(String? gender) {
  if (gender == 'Male') return whoWfhBoys;
  if (gender == 'Female') return whoWfhGirls;
  return null;
}

List<LmsRow>? _bmiTable(String? gender) {
  if (gender == 'Male') return whoBmiBoys;
  if (gender == 'Female') return whoBmiGirls;
  return null;
}

/// Full assessment from the measurements a nurse can collect in triage.
NutritionAssessment assessNutrition({
  double? muacCm,
  double? weightKg,
  double? heightCm,
  int? ageYears,
  int? ageMonths,
  String? gender,
  bool oedema = false,
}) {
  final notesEn = <String>[];
  final notesAr = <String>[];
  final months = resolveAgeMonths(ageYears: ageYears, ageMonths: ageMonths);
  final usedMidpoint = ageMonths == null && ageYears != null && months != null;

  double? muac;
  NutritionClass? muacStatus;
  final muacApplies = months == null || (months >= 6 && months < 60);
  if (muacCm != null && muacCm > 0) {
    muac = normalizeMuacCm(muacCm);
    if (muacApplies) {
      muacStatus = classifyMuac(muac);
    } else {
      notesEn.add('MUAC cut-offs apply to children 6–59 months, so MUAC was recorded but not classified.');
      notesAr.add('حدود MUAC للأطفال من 6 إلى 59 شهراً، لذلك سُجّل القياس دون تصنيف.');
    }
  }

  double? whz;
  NutritionClass? whzStatus;
  double? bmi;
  double? bmiz;
  NutritionClass? bmizStatus;

  if (weightKg != null && heightCm != null && weightKg > 0 && heightCm > 0) {
    bmi = weightKg / math.pow(heightCm / 100.0, 2);
    final sexKnown = gender == 'Male' || gender == 'Female';
    if (!sexKnown) {
      notesEn.add('Sex is required for a WHO z-score. Weight and height were stored without one.');
      notesAr.add('حساب Z-Score يحتاج الجنس. حُفظ الوزن والطول بدون درجة.');
    } else {
      final underTwo = months != null && months < 24;
      final primary = underTwo ? _lengthTable(gender) : _heightTable(gender);
      final secondary = underTwo ? _heightTable(gender) : _lengthTable(gender);
      // Unknown age: prefer height table at or above 65 cm, otherwise length.
      final first = months == null
          ? (heightCm >= 65 ? _heightTable(gender) : _lengthTable(gender))
          : primary;
      final second = months == null
          ? (heightCm >= 65 ? _lengthTable(gender) : _heightTable(gender))
          : secondary;
      final row = interpolateLms(first!, heightCm) ?? interpolateLms(second!, heightCm);
      if (row == null) {
        notesEn.add('Height is outside the WHO weight-for-height tables (45–120 cm).');
        notesAr.add('الطول خارج جداول منظمة الصحة للوزن مقابل الطول (45–120 سم).');
      } else {
        whz = whoZScore(weightKg, row);
        if (whz != null) whzStatus = classifyZScore(whz);
      }

      if (months != null && months >= 61 && months <= 228) {
        final bmiRow = interpolateLms(_bmiTable(gender)!, months.toDouble());
        if (bmiRow != null) {
          bmiz = whoZScore(bmi, bmiRow);
          if (bmiz != null) bmizStatus = classifyZScore(bmiz);
          if (usedMidpoint) {
            notesEn.add('Age was recorded in whole years, so BMI-for-age uses the middle of that year.');
            notesAr.add('العمر سُجّل بالسنوات، لذلك مؤشر كتلة الجسم للعمر يُحسب من منتصف السنة.');
          }
        }
      }
    }
  }

  if (oedema) {
    notesEn.add('Nutritional oedema is complicated SAM. Refer to a stabilisation centre, do not start OTP alone.');
    notesAr.add('الوذمة الغذائية سوء تغذية شديد مع مضاعفات. الإحالة لمركز الاستقرار، وليس برنامج OTP وحده.');
  }

  // Under-fives are classified with MUAC + WHZ. BMI-for-age starts at 61 months.
  final parts = <NutritionClass>[
    if (muacStatus != null) muacStatus,
    if (whzStatus != null) whzStatus,
    if (months != null && months >= 61 && bmizStatus != null) bmizStatus,
  ];
  var status = worstStatus(parts);
  if (oedema) status = NutritionClass.sam;
  if (parts.isEmpty && !oedema) status = NutritionClass.unknown;

  final sam = status == NutritionClass.sam;
  final mam = status == NutritionClass.mam;
  final needsInpatient = oedema;
  final referToOtp = sam && !needsInpatient;
  final referToSfp = mam && !sam;

  if (referToOtp) {
    notesEn.add('Uncomplicated SAM: refer to OTP if the appetite test passes and there is no medical complication.');
    notesAr.add('سوء تغذية شديد بلا مضاعفات: إحالة إلى OTP إذا نجح اختبار الشهية ولا توجد مضاعفات.');
  } else if (referToSfp) {
    notesEn.add('MAM: enrol in supplementary feeding (SFP), not OTP.');
    notesAr.add('سوء تغذية متوسط: برنامج التغذية التكميلية SFP، وليس OTP.');
  }

  return NutritionAssessment(
    status: status,
    muacCm: muac,
    muacStatus: muacStatus,
    whz: whz,
    whzStatus: whzStatus,
    bmi: bmi,
    bmiz: bmiz,
    bmizStatus: bmizStatus,
    referToOtp: referToOtp,
    referToSfp: referToSfp,
    needsInpatient: needsInpatient,
    usedAgeMidpoint: usedMidpoint && bmiz != null,
    notesEn: notesEn,
    notesAr: notesAr,
  );
}

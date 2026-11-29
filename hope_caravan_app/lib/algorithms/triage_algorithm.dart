/// HOPE field early-warning score.
///
/// A transparent adaptation of NEWS-style vital bands plus IMCI danger signs
/// for a caravan that records temperature, blood pressure, MUAC and danger
/// signs. It sorts the doctor queue. It does not replace a clinician.
enum TriageLevel { green, yellow, red }

class VitalsInput {
  const VitalsInput({
    this.temperatureC,
    this.bloodPressure,
    this.muacCm,
    this.ageYears,
    this.dangerSigns = const [],
  });

  final double? temperatureC;
  final String? bloodPressure;
  final double? muacCm;
  final int? ageYears;
  final List<String> dangerSigns;
}

class TriageResult {
  const TriageResult({
    required this.score,
    required this.level,
    required this.reasonsEn,
    required this.reasonsAr,
    required this.systolic,
    required this.diastolic,
  });

  final int score;
  final TriageLevel level;
  final List<String> reasonsEn;
  final List<String> reasonsAr;
  final int? systolic;
  final int? diastolic;

  String get color => switch (level) {
        TriageLevel.red => 'red',
        TriageLevel.yellow => 'yellow',
        TriageLevel.green => 'green',
      };

  String get labelEn => switch (level) {
        TriageLevel.red => 'Emergency',
        TriageLevel.yellow => 'Urgent',
        TriageLevel.green => 'Routine',
      };

  String get labelAr => switch (level) {
        TriageLevel.red => 'طارئ',
        TriageLevel.yellow => 'عاجل',
        TriageLevel.green => 'روتيني',
      };
}

/// Danger signs that make the visit red on their own.
const Set<String> kCriticalDangerSigns = {
  'unconscious',
  'convulsions',
  'chest_indrawing',
  'severe_bleeding',
  'unable_to_drink',
  'respiratory_distress',
};

/// Serious signs that add points but do not force red by themselves.
const Set<String> kMajorDangerSigns = {
  'lethargy',
  'severe_dehydration',
  'persistent_vomiting',
  'stiff_neck',
};

class ParsedBp {
  const ParsedBp(this.systolic, this.diastolic);
  final int? systolic;
  final int? diastolic;
}

ParsedBp parseBloodPressure(String? raw) {
  if (raw == null) return const ParsedBp(null, null);
  final match = RegExp(r'(\d{2,3})\s*/\s*(\d{2,3})').firstMatch(raw);
  if (match == null) return const ParsedBp(null, null);
  final sys = int.tryParse(match.group(1)!);
  final dia = int.tryParse(match.group(2)!);
  if (sys == null || dia == null) return const ParsedBp(null, null);
  if (sys < 50 || sys > 250 || dia < 20 || dia > 180 || dia >= sys) {
    return const ParsedBp(null, null);
  }
  return ParsedBp(sys, dia);
}

int _temperaturePoints(double t) {
  if (t < 35.0 || t >= 39.5) return 3;
  if (t < 36.0 || t >= 38.5) return 2;
  if (t >= 38.0) return 1;
  return 0;
}

int _systolicPoints(int systolic) {
  if (systolic < 90 || systolic >= 180) return 3;
  if (systolic < 100 || systolic >= 160) return 2;
  if (systolic < 110) return 1;
  return 0;
}

int _muacPoints(double muacCm) {
  if (muacCm < 11.5) return 3;
  if (muacCm < 12.5) return 1;
  return 0;
}

/// Early warning score from the vitals this caravan actually records.
TriageResult evaluateTriage(VitalsInput input) {
  var score = 0;
  var forcedRed = false;
  final reasonsEn = <String>[];
  final reasonsAr = <String>[];
  var anyThree = false;

  final temp = input.temperatureC;
  if (temp != null) {
    if (temp < 30 || temp > 45) {
      reasonsEn.add('Temperature looks implausible — please recheck.');
      reasonsAr.add('قراءة الحرارة غير منطقية — أعد القياس.');
    } else {
      final points = _temperaturePoints(temp);
      score += points;
      if (points == 3) anyThree = true;
      if (points >= 2) {
        reasonsEn.add('Temperature ${temp.toStringAsFixed(1)} °C');
        reasonsAr.add('الحرارة ${temp.toStringAsFixed(1)} °م');
      }
    }
  }

  final bp = parseBloodPressure(input.bloodPressure);
  if (bp.systolic != null) {
    final points = _systolicPoints(bp.systolic!);
    score += points;
    if (points == 3) anyThree = true;
    if (points >= 2) {
      reasonsEn.add('Systolic blood pressure ${bp.systolic} mmHg');
      reasonsAr.add('ضغط انقباضي ${bp.systolic} ملم زئبق');
    }
  }

  final muac = input.muacCm;
  final muacRelevant = input.ageYears == null || input.ageYears! < 5;
  if (muac != null && muac > 0 && muacRelevant) {
    final cm = muac > 40 ? muac / 10.0 : muac;
    final points = _muacPoints(cm);
    score += points;
    if (points == 3) anyThree = true;
    if (points > 0) {
      reasonsEn.add('MUAC ${cm.toStringAsFixed(1)} cm');
      reasonsAr.add('محيط الذراع ${cm.toStringAsFixed(1)} سم');
    }
  }

  for (final sign in input.dangerSigns) {
    if (kCriticalDangerSigns.contains(sign)) {
      forcedRed = true;
      score += 3;
      reasonsEn.add('Danger sign: ${_dangerEn(sign)}');
      reasonsAr.add('علامة خطورة: ${_dangerAr(sign)}');
    } else if (kMajorDangerSigns.contains(sign)) {
      score += 2;
      reasonsEn.add('Serious sign: ${_dangerEn(sign)}');
      reasonsAr.add('علامة مهمة: ${_dangerAr(sign)}');
    }
  }

  final TriageLevel level;
  if (forcedRed || score >= 5 || anyThree) {
    level = TriageLevel.red;
  } else if (score >= 1) {
    // A single abnormal vital (fever from 38.0, mild hypotension, MAM) is urgent.
    level = TriageLevel.yellow;
  } else {
    level = TriageLevel.green;
  }

  if (reasonsEn.isEmpty) {
    reasonsEn.add('No early-warning trigger.');
    reasonsAr.add('لا توجد علامة إنذار مبكر.');
  }

  return TriageResult(
    score: score,
    level: level,
    reasonsEn: reasonsEn,
    reasonsAr: reasonsAr,
    systolic: bp.systolic,
    diastolic: bp.diastolic,
  );
}

/// Doctor queue: red, then yellow, then green, then earliest arrival.
List<T> sortByTriage<T>(
  List<T> items, {
  required TriageResult Function(T item) triage,
  required DateTime Function(T item) arrived,
}) {
  final copy = [...items];
  int rank(TriageLevel level) => switch (level) {
        TriageLevel.red => 0,
        TriageLevel.yellow => 1,
        TriageLevel.green => 2,
      };
  copy.sort((a, b) {
    final byLevel = rank(triage(a).level).compareTo(rank(triage(b).level));
    if (byLevel != 0) return byLevel;
    return arrived(a).compareTo(arrived(b));
  });
  return copy;
}

String _dangerEn(String id) => switch (id) {
      'unconscious' => 'unconscious',
      'convulsions' => 'convulsions',
      'chest_indrawing' => 'chest indrawing',
      'severe_bleeding' => 'severe bleeding',
      'unable_to_drink' => 'unable to drink',
      'respiratory_distress' => 'severe respiratory distress',
      'lethargy' => 'lethargy',
      'severe_dehydration' => 'severe dehydration',
      'persistent_vomiting' => 'persistent vomiting',
      'stiff_neck' => 'stiff neck',
      _ => id,
    };

String _dangerAr(String id) => switch (id) {
      'unconscious' => 'فاقد الوعي',
      'convulsions' => 'تشنجات',
      'chest_indrawing' => 'انخفاض الصدر',
      'severe_bleeding' => 'نزيف شديد',
      'unable_to_drink' => 'لا يستطيع الشرب',
      'respiratory_distress' => 'ضيق تنفس شديد',
      'lethargy' => 'خمول',
      'severe_dehydration' => 'جفاف شديد',
      'persistent_vomiting' => 'قيء مستمر',
      'stiff_neck' => 'تيبس الرقبة',
      _ => id,
    };

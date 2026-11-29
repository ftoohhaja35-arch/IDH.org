import 'nutrition_algorithm.dart';

/// Shown once above the suggestion list. Suggestions are not orders.
const String kCdsDisclaimerEn =
    'Decision support only. The clinician confirms the diagnosis and the dose.';
const String kCdsDisclaimerAr =
    'مساعدة للقرار فقط. الطبيب يؤكد التشخيص والجرعة.';

class CdsLab {
  const CdsLab({required this.testType, required this.result});

  final String testType;
  final String result;
}

class CdsInput {
  const CdsInput({
    this.temperatureC,
    this.systolic,
    this.diastolic,
    this.ageYears,
    this.gender,
    this.weightKg,
    this.heightCm,
    this.muacCm,
    this.oedema = false,
    this.symptoms = const [],
    this.dangerSigns = const [],
    this.labs = const [],
  });

  final double? temperatureC;
  final int? systolic;
  final int? diastolic;
  final int? ageYears;
  final String? gender;
  final double? weightKg;
  final double? heightCm;
  final double? muacCm;
  final bool oedema;
  final List<String> symptoms;
  final List<String> dangerSigns;
  final List<CdsLab> labs;

  bool hasSymptom(String id) => symptoms.contains(id);
  bool hasDanger(String id) => dangerSigns.contains(id);
}

class CdsSuggestion {
  const CdsSuggestion({
    required this.id,
    required this.icd10,
    required this.titleEn,
    required this.titleAr,
    required this.likelihood,
    required this.reasonsEn,
    required this.reasonsAr,
    required this.actionsEn,
    required this.actionsAr,
    required this.referral,
  });

  final String id;
  final String icd10;
  final String titleEn;
  final String titleAr;

  /// `confirmed`, `likely`, or `possible`.
  final String likelihood;
  final List<String> reasonsEn;
  final List<String> reasonsAr;
  final List<String> actionsEn;
  final List<String> actionsAr;
  final bool referral;
}

int _likelihoodRank(String value) => switch (value) {
      'confirmed' => 0,
      'likely' => 1,
      _ => 2,
    };

/// Rule-based protocols for the diagnoses this caravan sees most.
///
/// Drug names follow public WHO/IMCI and malaria-treatment guidance.
/// Doses that depend on a chart say so, except artemether-lumefantrine,
/// whose tablet count by weight band is fixed in the WHO malaria guidelines.
List<CdsSuggestion> suggestClinicalCare(CdsInput input) {
  final out = <CdsSuggestion>[];
  final fever = input.hasSymptom('fever') ||
      (input.temperatureC != null && input.temperatureC! >= 37.5);
  final malariaLab = _lab(input, 'Malaria');
  final malariaPositive = malariaLab != null && _isPositive(malariaLab.result);
  final malariaNegative = malariaLab != null && _isNegative(malariaLab.result);

  if (malariaPositive ||
      (fever &&
          !malariaNegative &&
          (input.hasSymptom('chills') ||
              input.hasSymptom('headache') ||
              input.hasSymptom('vomiting') ||
              malariaLab == null && input.hasSymptom('fever')))) {
    final confirmed = malariaPositive;
    final reasonsEn = <String>[
      if (confirmed) 'Malaria test is positive.',
      if (fever) 'Fever or temperature at or above 37.5 °C.',
      if (input.hasSymptom('chills')) 'Chills reported.',
      if (input.hasSymptom('headache')) 'Headache reported.',
    ];
    final reasonsAr = <String>[
      if (confirmed) 'فحص الملاريا موجب.',
      if (fever) 'حمى أو حرارة 37.5 °م أو أعلى.',
      if (input.hasSymptom('chills')) 'قشعريرة.',
      if (input.hasSymptom('headache')) 'صداع.',
    ];
    final strong = confirmed ||
        input.hasSymptom('chills') ||
        input.hasSymptom('headache') ||
        input.hasSymptom('vomiting');
    if (confirmed || (fever && strong)) {
      out.add(
        CdsSuggestion(
          id: 'malaria',
          icd10: 'B50.9',
          titleEn: 'Malaria (P. falciparum, Darfur)',
          titleAr: 'ملاريا (فايسبارم، دارفور)',
          likelihood: confirmed ? 'confirmed' : 'likely',
          reasonsEn: reasonsEn,
          reasonsAr: reasonsAr,
          actionsEn: [
            if (!confirmed) 'Do a malaria RDT before treating.',
            'First-line: artemether-lumefantrine 20/120 mg, twice daily for 3 days with food or milk. ${_alBand(input.weightKg)}',
            'Paracetamol for fever. Ask the patient to return if they cannot drink or become confused.',
          ],
          actionsAr: [
            if (!confirmed) 'اعمل فحص ملاريا سريع قبل العلاج.',
            'الخط الأول: أرتميثير-لوميفانترين 20/120 مجم مرتين يومياً لثلاثة أيام مع طعام أو حليب. ${_alBandAr(input.weightKg)}',
            'باراسيتامول للحرارة. أعد المراجعة إذا تعذر الشرب أو حدث اضطراب وعي.',
          ],
          referral: input.hasDanger('unconscious') || input.hasDanger('convulsions'),
        ),
      );
    }
  }

  if (input.hasSymptom('diarrhea') || input.hasSymptom('bloody_diarrhea')) {
    final bloody = input.hasSymptom('bloody_diarrhea');
    final severe = input.hasDanger('severe_dehydration') || input.hasDanger('unable_to_drink');
    out.add(
      CdsSuggestion(
        id: bloody ? 'dysentery' : 'diarrhea',
        icd10: bloody ? 'A03.9' : 'A09',
        titleEn: bloody ? 'Bloody diarrhea / dysentery' : 'Acute diarrhea',
        titleAr: bloody ? 'إسهال مدمى / زحار' : 'إسهال حاد',
        likelihood: 'likely',
        reasonsEn: [
          if (bloody) 'Blood in the stool.',
          if (input.hasSymptom('diarrhea')) 'Loose stools reported.',
          if (severe) 'Danger sign of severe dehydration or inability to drink.',
        ],
        reasonsAr: [
          if (bloody) 'دم في البراز.',
          if (input.hasSymptom('diarrhea')) 'براز لين أو إسهال.',
          if (severe) 'علامة خطورة: جفاف شديد أو عدم القدرة على الشرب.',
        ],
        actionsEn: [
          if (severe)
            'Severe dehydration or unable to drink: refer now. Do not send home on ORS alone.'
          else
            'Low-osmolarity ORS after each loose stool (WHO Plan A, or Plan B if there is some dehydration). Continue feeding.',
          _zincLine(input.ageYears),
          if (bloody)
            'Bloody diarrhea: follow the national dysentery protocol. Do not give metronidazole to every case. Refer a young, febrile, or toxic patient.',
        ],
        actionsAr: [
          if (severe)
            'جفاف شديد أو لا يستطيع الشرب: إحالة الآن. لا يُكتفى بمحلول الإماهة في المنزل.'
          else
            'محلول إماهة منخفض الأسمولية بعد كل إسهال (خطة WHO أ، أو ب إذا كان هناك بعض الجفاف). استمر في الإطعام.',
          _zincLineAr(input.ageYears),
          if (bloody)
            'إسهال مدمى: اتبع بروتوكول الزحار الوطني. لا يُعطى ميترونيدازول لكل حالة. أحِل الطفل الصغير أو المحموم أو المنهك.',
        ],
        referral: severe || (bloody && (input.ageYears != null && input.ageYears! < 5)),
      ),
    );
  }

  final cough = input.hasSymptom('cough');
  final fast = input.hasSymptom('fast_breathing') || input.hasDanger('chest_indrawing') || input.hasDanger('respiratory_distress');
  final chest = input.hasDanger('chest_indrawing') || input.hasDanger('respiratory_distress');
  if (cough && (fast || (input.temperatureC != null && input.temperatureC! >= 38))) {
    out.add(
      CdsSuggestion(
        id: 'pneumonia',
        icd10: 'J18.9',
        titleEn: chest ? 'Severe pneumonia' : 'Pneumonia',
        titleAr: chest ? 'التهاب رئوي شديد' : 'التهاب رئوي',
        likelihood: 'likely',
        reasonsEn: [
          'Cough.',
          if (input.hasSymptom('fast_breathing')) 'Fast breathing.',
          if (chest) 'Chest indrawing or respiratory distress.',
          if (input.temperatureC != null && input.temperatureC! >= 38)
            'Temperature ${input.temperatureC!.toStringAsFixed(1)} °C.',
        ],
        reasonsAr: [
          'سعال.',
          if (input.hasSymptom('fast_breathing')) 'تنفس سريع.',
          if (chest) 'انخفاض الصدر أو ضيق تنفس.',
          if (input.temperatureC != null && input.temperatureC! >= 38)
            'الحرارة ${input.temperatureC!.toStringAsFixed(1)} °م.',
        ],
        actionsEn: [
          if (chest)
            'Severe pneumonia: refer. Give the first antibiotic dose only if referral will be delayed and a clinician is present.'
          else
            'Non-severe pneumonia: amoxicillin using the WHO IMCI weight-band chart (40 mg/kg/dose twice daily for 5 days). Confirm the tablet count on the chart.',
          'Review tomorrow if breathing worsens, or sooner if the child cannot drink.',
        ],
        actionsAr: [
          if (chest)
            'التهاب رئوي شديد: إحالة. لا تُعطى الجرعة الأولى إلا إذا تأخر التحويل والطبيب موجود.'
          else
            'التهاب رئوي غير شديد: أموكسيسيلين حسب جدول الوزن في IMCI (40 مجم/كجم/جرعة مرتين يومياً لخمسة أيام). تأكد عدد الأقراص من الجدول.',
          'راجع غداً إذا ساء التنفس، أو فوراً إذا تعذر الشرب.',
        ],
        referral: chest,
      ),
    );
  }

  final nutrition = assessNutrition(
    muacCm: input.muacCm,
    weightKg: input.weightKg,
    heightCm: input.heightCm,
    ageYears: input.ageYears,
    gender: input.gender,
    oedema: input.oedema,
  );
  if (nutrition.status == NutritionClass.sam || nutrition.status == NutritionClass.mam) {
    final sam = nutrition.status == NutritionClass.sam;
    out.add(
      CdsSuggestion(
        id: sam ? 'sam' : 'mam',
        icd10: sam ? 'E43' : 'E44.0',
        titleEn: sam ? 'Severe acute malnutrition' : 'Moderate acute malnutrition',
        titleAr: sam ? 'سوء تغذية حاد شديد' : 'سوء تغذية حاد متوسط',
        likelihood: 'likely',
        reasonsEn: [
          'Nutrition algorithm: ${nutrition.statusEn}.',
          if (nutrition.muacCm != null) 'MUAC ${nutrition.muacCm!.toStringAsFixed(1)} cm.',
          if (nutrition.whz != null) 'WHZ ${nutrition.whz!.toStringAsFixed(1)}.',
          if (input.oedema) 'Nutritional oedema.',
        ],
        reasonsAr: [
          'خوارزمية التغذية: ${nutrition.statusAr}.',
          if (nutrition.muacCm != null) 'محيط الذراع ${nutrition.muacCm!.toStringAsFixed(1)} سم.',
          if (nutrition.whz != null) 'الوزن مقابل الطول ${nutrition.whz!.toStringAsFixed(1)}.',
          if (input.oedema) 'وذمة غذائية.',
        ],
        actionsEn: [
          if (nutrition.needsInpatient)
            'Complicated SAM: refer to a stabilisation centre. Do not send RUTF home as the only plan.'
          else if (sam)
            'Uncomplicated SAM: appetite test, then RUTF and OTP enrolment. Flag the OTP referral.',
          if (nutrition.referToSfp) 'MAM: supplementary feeding programme, not OTP.',
          ...nutrition.notesEn,
        ],
        actionsAr: [
          if (nutrition.needsInpatient)
            'سوء تغذية شديد مع مضاعفات: مركز استقرار. لا يُكتفى بإرسال RUTF للمنزل.'
          else if (sam)
            'سوء تغذية شديد بلا مضاعفات: اختبار الشهية ثم RUTF وتسجيل OTP. علّم إحالة OTP.',
          if (nutrition.referToSfp) 'سوء تغذية متوسط: تغذية تكميلية SFP وليس OTP.',
          ...nutrition.notesAr,
        ],
        referral: nutrition.needsInpatient || nutrition.referToOtp,
      ),
    );
  }

  if (input.hasSymptom('wound')) {
    final infected = fever || input.hasSymptom('vomiting');
    out.add(
      CdsSuggestion(
        id: 'wound',
        icd10: 'T14.1',
        titleEn: 'Open wound',
        titleAr: 'جرح',
        likelihood: 'possible',
        reasonsEn: [
          'Wound reported.',
          if (fever) 'Fever, so look for spreading infection.',
        ],
        reasonsAr: [
          'يوجد جرح.',
          if (fever) 'حمى، ابحث عن التهاب منتشر.',
        ],
        actionsEn: [
          'Wash with clean water or saline, dress, and check tetanus history.',
          if (infected)
            'Signs of infection: antibiotic per the national wound protocol, and refer if the redness is spreading or the patient is toxic.'
          else
            'No systemic sign recorded. Dress and review. Refer deep, dirty, or bite wounds.',
        ],
        actionsAr: [
          'اغسل بماء نظيف أو محلول ملحي، وضمّد، واسأل عن التيتانوس.',
          if (infected)
            'علامات التهاب: مضاد حيوي حسب البروتوكول الوطني، وأحِل إذا انتشر الاحمرار أو ساءت الحالة.'
          else
            'لا توجد علامة جهازية مسجلة. ضمّد وراجع. أحِل الجرح العميق أو المتسخ أو العضة.',
        ],
        referral: false,
      ),
    );
  }

  final glucose = _numericLab(input, 'Blood Sugar');
  final glucoseMg = glucose == null ? null : (glucose < 30 ? glucose * 18.0 : glucose);
  if (input.hasSymptom('known_diabetes') || (glucoseMg != null && glucoseMg >= 200)) {
    final emergency = (glucoseMg != null && glucoseMg >= 300) || input.hasDanger('unconscious');
    out.add(
      CdsSuggestion(
        id: 'diabetes',
        icd10: 'E11.9',
        titleEn: 'Diabetes',
        titleAr: 'سكري',
        likelihood: glucoseMg != null && glucoseMg >= 200 ? 'likely' : 'possible',
        reasonsEn: [
          if (glucoseMg != null) 'Blood sugar about ${glucoseMg.round()} mg/dL.',
          if (input.hasSymptom('known_diabetes')) 'Known diabetes.',
          if (input.hasSymptom('polyuria')) 'Polyuria.',
        ],
        reasonsAr: [
          if (glucoseMg != null) 'سكر الدم حوالي ${glucoseMg.round()} مجم/دل.',
          if (input.hasSymptom('known_diabetes')) 'سكري معروف.',
          if (input.hasSymptom('polyuria')) 'كثرة التبول.',
        ],
        actionsEn: [
          if (emergency)
            'Very high sugar or unconscious: refer the same day. Do not start a new oral drug and send them away.'
          else
            'Counsel on food and danger signs. Metformin is a common adult option only after a clinician confirms type 2 diabetes and kidney risk is acceptable.',
          'Recheck on another day before calling it a new diagnosis if the patient is not unwell.',
        ],
        actionsAr: [
          if (emergency)
            'سكر مرتفع جداً أو فقدان وعي: إحالة في نفس اليوم. لا تبدأ حبة جديدة وتصرف المريض.'
          else
            'توعية غذائية وعلامات الخطورة. ميتفورمين خيار شائع للبالغ بعد أن يؤكد الطبيب سكري النوع الثاني وأن الكلى تسمح.',
          'أعد الفحص في يوم آخر قبل تثبيت تشخيص جديد إذا كان المريض مستقراً.',
        ],
        referral: emergency,
      ),
    );
  }

  final sys = input.systolic;
  final dia = input.diastolic;
  final highBp = (sys != null && sys >= 140) || (dia != null && dia >= 90) || input.hasSymptom('known_hypertension');
  if (highBp) {
    final crisis = (sys != null && sys >= 180) || (dia != null && dia >= 120);
    final womanOfChildbearingAge = input.gender == 'Female' &&
        input.ageYears != null &&
        input.ageYears! >= 15 &&
        input.ageYears! <= 49;
    out.add(
      CdsSuggestion(
        id: 'hypertension',
        icd10: 'I10',
        titleEn: crisis ? 'Hypertensive emergency range' : 'Raised blood pressure',
        titleAr: crisis ? 'ارتفاع ضغط في مدى الطوارئ' : 'ارتفاع ضغط الدم',
        likelihood: (sys != null && sys >= 140) || (dia != null && dia >= 90) ? 'likely' : 'possible',
        reasonsEn: [
          if (sys != null) 'Systolic $sys mmHg.',
          if (dia != null) 'Diastolic $dia mmHg.',
        ],
        reasonsAr: [
          if (sys != null) 'الانقباضي $sys ملم زئبق.',
          if (dia != null) 'الانبساطي $dia ملم زئبق.',
        ],
        actionsEn: [
          if (crisis)
            'Systolic at or above 180 or diastolic at or above 120: rest, recheck, and refer the same day if it stays high or there is headache, chest pain, or weakness.'
          else
            'Recheck after rest. If it stays at or above 140/90 in an adult, counsel on salt and refer or start treatment per the national protocol. Amlodipine 5 mg daily is a common adult first line.',
          if (womanOfChildbearingAge) 'Ask about pregnancy before any blood-pressure medicine. Refer if pregnant.',
        ],
        actionsAr: [
          if (crisis)
            'انقباضي 180 أو أكثر أو انبساطي 120 أو أكثر: راحة ثم أعد القياس، وأحِل في نفس اليوم إذا بقي مرتفعاً أو ظهر صداع أو ألم صدر أو ضعف.'
          else
            'أعد القياس بعد الراحة. إذا بقي 140/90 أو أكثر عند بالغ: قلل الملح، وأحِل أو ابدأ العلاج حسب البروتوكول. أملوديبين 5 مجم يومياً خط أول شائع للبالغ.',
          if (womanOfChildbearingAge) 'اسأل عن الحمل قبل أي دواء للضغط. أحِل إذا كانت حاملاً.',
        ],
        referral: crisis || womanOfChildbearingAge,
      ),
    );
  }

  final hb = _numericLab(input, 'Hemoglobin');
  if (hb != null && hb < 11) {
    final severe = hb < 7;
    out.add(
      CdsSuggestion(
        id: 'anemia',
        icd10: 'D64.9',
        titleEn: severe ? 'Severe anemia' : 'Anemia',
        titleAr: severe ? 'فقر دم شديد' : 'فقر دم',
        likelihood: 'confirmed',
        reasonsEn: ['Hemoglobin ${hb.toStringAsFixed(1)} g/dL.'],
        reasonsAr: ['الهيموغلوبين ${hb.toStringAsFixed(1)} جم/دل.'],
        actionsEn: [
          if (severe)
            'Hemoglobin under 7 g/dL: refer for transfusion assessment. Do not rely on iron tablets alone today.'
          else
            'Iron (ferrous sulfate) per the national schedule, plus deworming where the protocol includes it. Check malaria in a febrile child.',
        ],
        actionsAr: [
          if (severe)
            'هيموغلوبين أقل من 7 جم/دل: إحالة لتقييم النقل. لا تعتمد على حبوب الحديد وحدها اليوم.'
          else
            'حديد (كبريتات الحديدوز) حسب الجدول الوطني، مع طارد الديدان إذا كان ضمن البروتوكول. افحص الملاريا إذا كان الطفل محموماً.',
        ],
        referral: severe,
      ),
    );
  }

  final urine = _lab(input, 'Urine');
  if (urine != null && _isPositive(urine.result)) {
    out.add(
      CdsSuggestion(
        id: 'urine',
        icd10: 'N39.0',
        titleEn: 'Abnormal urine result',
        titleAr: 'نتيجة بول غير طبيعية',
        likelihood: 'possible',
        reasonsEn: ['Urine result marked positive.'],
        reasonsAr: ['نتيجة البول سُجّلت موجبة.'],
        actionsEn: [
          'Treat as a urinary infection only if there are urinary symptoms. Use the national antibiotic protocol. Refer infants, pregnant women, and anyone who looks toxic.',
        ],
        actionsAr: [
          'لا تعاملها كالتهاب مسالك إلا مع أعراض بولية. استخدم بروتوكول المضاد الوطني. أحِل الرضع والحامل ومن تبدو حالته سيئة.',
        ],
        referral: input.ageYears != null && input.ageYears! < 1,
      ),
    );
  }

  out.sort((a, b) {
    final byRank = _likelihoodRank(a.likelihood).compareTo(_likelihoodRank(b.likelihood));
    if (byRank != 0) return byRank;
    return a.icd10.compareTo(b.icd10);
  });
  return out;
}

CdsLab? _lab(CdsInput input, String test) {
  for (final lab in input.labs) {
    if (lab.testType.toLowerCase() == test.toLowerCase()) return lab;
  }
  return null;
}

double? _numericLab(CdsInput input, String test) {
  final lab = _lab(input, test);
  if (lab == null) return null;
  final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(lab.result.replaceAll(',', '.'));
  if (match == null) return null;
  return double.tryParse(match.group(0)!);
}

bool _isPositive(String result) {
  final v = result.trim().toLowerCase();
  return v == 'positive' || v == 'pos' || v == '+' || v == 'موجب' || v.startsWith('pos');
}

bool _isNegative(String result) {
  final v = result.trim().toLowerCase();
  return v == 'negative' || v == 'neg' || v == '-' || v == 'سالب' || v.startsWith('neg');
}

String _alBand(double? weightKg) {
  if (weightKg == null || weightKg <= 0) {
    return 'Tablet count per dose by WHO weight band: 5–<15 kg one, 15–<25 kg two, 25–<35 kg three, ≥35 kg four.';
  }
  if (weightKg < 5) {
    return 'Under 5 kg: do not use the standard tablet band. Refer.';
  }
  final tablets = weightKg < 15
      ? 1
      : weightKg < 25
          ? 2
          : weightKg < 35
              ? 3
              : 4;
  return 'At ${weightKg.toStringAsFixed(weightKg == weightKg.roundToDouble() ? 0 : 1)} kg: $tablets tablet(s) of 20/120 mg per dose.';
}

String _alBandAr(double? weightKg) {
  if (weightKg == null || weightKg <= 0) {
    return 'عدد الأقراص في الجرعة حسب وزن WHO: 5–<15 كجم قرص، 15–<25 قرصان، 25–<35 ثلاثة، ≥35 أربعة.';
  }
  if (weightKg < 5) {
    return 'أقل من 5 كجم: لا تستخدم جدول الأقراص المعتاد. أحِل.';
  }
  final tablets = weightKg < 15
      ? 1
      : weightKg < 25
          ? 2
          : weightKg < 35
              ? 3
              : 4;
  return 'عند ${weightKg.toStringAsFixed(weightKg == weightKg.roundToDouble() ? 0 : 1)} كجم: $tablets قرص 20/120 مجم في كل جرعة.';
}

String _zincLine(int? ageYears) {
  if (ageYears == null) {
    return 'Zinc for 10–14 days: 10 mg daily under 6 months, 20 mg daily from 6 months.';
  }
  if (ageYears >= 1) {
    return 'Zinc 20 mg daily for 10–14 days.';
  }
  return 'Zinc for 10–14 days: 10 mg daily if under 6 months, otherwise 20 mg daily.';
}

String _zincLineAr(int? ageYears) {
  if (ageYears == null) {
    return 'زنك لمدة 10–14 يوماً: 10 مجم يومياً تحت 6 أشهر، و20 مجم من 6 أشهر.';
  }
  if (ageYears >= 1) {
    return 'زنك 20 مجم يومياً لمدة 10–14 يوماً.';
  }
  return 'زنك لمدة 10–14 يوماً: 10 مجم يومياً إذا كان أقل من 6 أشهر، وإلا 20 مجم.';
}

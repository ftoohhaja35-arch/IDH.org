class SiteInfo {
  const SiteInfo(this.id, this.en, this.ar, this.code, this.camps, this.hospital);
  final String id;
  final String en;
  final String ar;
  final String code;
  final List<String> camps;
  final String hospital;
}

class RoleInfo {
  const RoleInfo(this.id, this.en, this.ar);
  final String id;
  final String en;
  final String ar;
}

class DrugDef {
  const DrugDef(this.key, this.en, this.ar, this.unitEn, this.unitAr, this.minLevel);
  final String key;
  final String en;
  final String ar;
  final String unitEn;
  final String unitAr;
  final int minLevel;
}

class DiagnosisOption {
  const DiagnosisOption(this.icd10, this.en, this.ar);
  final String icd10;
  final String en;
  final String ar;
}

class NamedId {
  const NamedId(this.id, this.en, this.ar);
  final String id;
  final String en;
  final String ar;
}

class LabTestDef {
  const LabTestDef(this.id, this.en, this.ar, this.unit, this.qualitative);
  final String id;
  final String en;
  final String ar;
  final String unit;
  final bool qualitative;
}

const kSites = <SiteInfo>[
  SiteInfo('Tawila', 'Tawila', 'طويلة', 'TWL', ['Tawila', 'Dali'], 'Tawila Rural Hospital'),
  SiteInfo('El Fasher', 'El Fasher', 'الفاشر', 'FSR', ['Zamzam', 'Abu Shouk'], 'El Fasher Teaching Hospital'),
  SiteInfo('El Geneina', 'El Geneina', 'الجنينة', 'GEN', ['Ardamata'], 'Geneina Teaching Hospital'),
  SiteInfo('Zalingei', 'Zalingei', 'زالنجي', 'ZAL', ['Hamedia'], 'Zalingei Hospital'),
  SiteInfo('Nyala', 'Nyala', 'نيالا', 'NYL', ['Kalma', 'Otash'], 'Nyala Teaching Hospital'),
];

const kRoles = <RoleInfo>[
  RoleInfo('Admin', 'Admin', 'مدير النظام'),
  RoleInfo('MedicalDirector', 'General Medical Director', 'المدير الطبي العام'),
  RoleInfo('Doctor', 'Doctor', 'طبيب'),
  RoleInfo('Nurse', 'Nurse', 'تمريض'),
  RoleInfo('Pharmacist', 'Pharmacist', 'صيدلي'),
  RoleInfo('Lab', 'Lab Tech', 'فني مختبر'),
  RoleInfo('Viewer', 'Viewer (read only)', 'ممول — عرض فقط'),
];

const kDrugs = <DrugDef>[
  DrugDef('AL', 'Artemether-Lumefantrine 20/120', 'أرتميثير-لوميفانترين 20/120', 'tablet', 'قرص', 40),
  DrugDef('ORS', 'ORS sachet', 'كيس محلول إماهة', 'sachet', 'كيس', 50),
  DrugDef('ZINC', 'Zinc 20mg', 'زنك 20 مجم', 'tablet', 'قرص', 30),
  DrugDef('AMOX', 'Amoxicillin 250mg', 'أموكسيسيلين 250 مجم', 'tablet', 'قرص', 40),
  DrugDef('PARA', 'Paracetamol 500mg', 'باراسيتامول 500 مجم', 'tablet', 'قرص', 40),
  DrugDef('ALB', 'Albendazole 400mg', 'ألبيندازول 400 مجم', 'tablet', 'قرص', 20),
  DrugDef('RUTF', 'RUTF sachet', 'كيس تغذية علاجية RUTF', 'sachet', 'كيس', 30),
  DrugDef('METRO', 'Metronidazole 250mg', 'ميترونيدازول 250 مجم', 'tablet', 'قرص', 20),
  DrugDef('AMLO', 'Amlodipine 5mg', 'أملوديبين 5 مجم', 'tablet', 'قرص', 20),
  DrugDef('MET', 'Metformin 500mg', 'ميتفورمين 500 مجم', 'tablet', 'قرص', 15),
  DrugDef('FE', 'Ferrous sulfate 200mg', 'كبريتات الحديدوز 200 مجم', 'tablet', 'قرص', 20),
  DrugDef('CTX', 'Cotrimoxazole 480mg', 'كوتريموكسازول 480 مجم', 'tablet', 'قرص', 20),
];

const kDiagnoses = <DiagnosisOption>[
  DiagnosisOption('B50.9', 'Malaria', 'ملاريا'),
  DiagnosisOption('A09', 'Diarrhea', 'إسهال'),
  DiagnosisOption('A03.9', 'Dysentery', 'زحار'),
  DiagnosisOption('J18.9', 'Pneumonia', 'التهاب رئوي'),
  DiagnosisOption('E43', 'Severe acute malnutrition', 'سوء تغذية شديد'),
  DiagnosisOption('E44.0', 'Moderate acute malnutrition', 'سوء تغذية متوسط'),
  DiagnosisOption('T14.1', 'Open wound', 'جرح'),
  DiagnosisOption('E11.9', 'Type 2 diabetes', 'سكري'),
  DiagnosisOption('I10', 'Hypertension', 'ارتفاع ضغط الدم'),
  DiagnosisOption('D64.9', 'Anemia', 'فقر الدم'),
  DiagnosisOption('J06.9', 'Upper respiratory infection', 'التهاب تنفسي علوي'),
  DiagnosisOption('N39.0', 'Urinary tract infection', 'التهاب مسالك بولية'),
  DiagnosisOption('B82.9', 'Intestinal parasitism', 'طفيليات معوية'),
  DiagnosisOption('L30.9', 'Dermatitis', 'التهاب جلدي'),
  DiagnosisOption('H10.9', 'Conjunctivitis', 'التهاب ملتحمة'),
  DiagnosisOption('R50.9', 'Fever unspecified', 'حمى غير محددة'),
  DiagnosisOption('O09.9', 'Pregnancy supervision', 'متابعة حمل'),
];

const kSymptoms = <NamedId>[
  NamedId('fever', 'Fever', 'حمى'),
  NamedId('chills', 'Chills', 'قشعريرة'),
  NamedId('headache', 'Headache', 'صداع'),
  NamedId('diarrhea', 'Diarrhea', 'إسهال'),
  NamedId('bloody_diarrhea', 'Bloody diarrhea', 'إسهال مدمى'),
  NamedId('cough', 'Cough', 'سعال'),
  NamedId('fast_breathing', 'Fast breathing', 'تنفس سريع'),
  NamedId('vomiting', 'Vomiting', 'قيء'),
  NamedId('wound', 'Wound', 'جرح'),
  NamedId('poor_feeding', 'Poor feeding', 'ضعف الرضاعة'),
  NamedId('polyuria', 'Polyuria', 'كثرة التبول'),
  NamedId('known_diabetes', 'Known diabetes', 'سكري معروف'),
  NamedId('known_hypertension', 'Known hypertension', 'ضغط معروف'),
];

const kDangerSigns = <NamedId>[
  NamedId('unconscious', 'Unconscious', 'فاقد الوعي'),
  NamedId('convulsions', 'Convulsions', 'تشنجات'),
  NamedId('chest_indrawing', 'Chest indrawing', 'انخفاض الصدر'),
  NamedId('severe_bleeding', 'Severe bleeding', 'نزيف شديد'),
  NamedId('unable_to_drink', 'Unable to drink', 'لا يستطيع الشرب'),
  NamedId('respiratory_distress', 'Respiratory distress', 'ضيق تنفس شديد'),
  NamedId('lethargy', 'Lethargy', 'خمول'),
  NamedId('severe_dehydration', 'Severe dehydration', 'جفاف شديد'),
  NamedId('persistent_vomiting', 'Persistent vomiting', 'قيء مستمر'),
  NamedId('stiff_neck', 'Stiff neck', 'تيبس الرقبة'),
];

const kLabTests = <LabTestDef>[
  LabTestDef('Malaria', 'Malaria RDT', 'فحص ملاريا', 'RDT', true),
  LabTestDef('Hemoglobin', 'Hemoglobin', 'هيموغلوبين', 'g/dL', false),
  LabTestDef('Blood Sugar', 'Blood glucose', 'سكر الدم', 'mg/dL', false),
  LabTestDef('Urine', 'Urinalysis', 'تحليل البول', 'dipstick', true),
  LabTestDef('Cholera', 'Cholera / stool RDT', 'كوليرا / فحص البراز', 'RDT', true),
];

const kExtraHospitals = <String>[
  'OTP / Stabilisation Centre',
];

SiteInfo siteById(String id) {
  return kSites.firstWhere((s) => s.id == id, orElse: () => kSites.first);
}

String siteCode(String site) => siteById(site).code;

DrugDef? drugByName(String name) {
  for (final drug in kDrugs) {
    if (drug.en == name || drug.key == name) return drug;
  }
  return null;
}

DrugDef? drugByKey(String key) {
  for (final drug in kDrugs) {
    if (drug.key == key) return drug;
  }
  return null;
}

DiagnosisOption? diagnosisByIcd(String? code) {
  if (code == null || code.isEmpty) return null;
  for (final item in kDiagnoses) {
    if (item.icd10 == code) return item;
  }
  return null;
}

String diagnosisLabel(String? code, String? fallback, bool arabic) {
  final known = diagnosisByIcd(code);
  if (known != null) return arabic ? known.ar : known.en;
  return fallback ?? '';
}

String drugLabel(String name, bool arabic) {
  final known = drugByName(name);
  if (known == null) return name;
  return arabic ? known.ar : known.en;
}

String stockId(String site, String drugKey) => 'STK-${siteCode(site)}-$drugKey';

bool roleCan(String? role, String area) {
  if (role == null) return false;
  if (role == 'Admin') return true;
  if (role == 'MedicalDirector') {
    return const {
      'dashboard',
      'clinic',
      'pharmacy',
      'lab',
      'nutrition',
      'reports',
      'referrals',
      'directives',
      'medical-reports',
      'finance',
    }.contains(area);
  }
  const access = {
    'Doctor': ['dashboard', 'register', 'clinic', 'lab', 'nutrition', 'reports', 'referrals'],
    'Nurse': ['dashboard', 'register', 'nutrition', 'reports'],
    'Pharmacist': ['dashboard', 'pharmacy', 'reports'],
    'Lab': ['dashboard', 'lab', 'reports', 'directives'],
    'Viewer': ['dashboard', 'reports'],
  };
  return access[role]?.contains(area) ?? false;
}

/// What the shell opens before a settings module toggle hides it.
///
/// Directives are visible to every working role. Finance stays with admin,
/// the medical director, and the read-only viewer. Viewers cannot open a
/// clinical module.
bool shellAllows(String? role, String area) {
  if (role == null || role.isEmpty) return false;
  // The phone shell (dashboard, patients, inventory, more) is how every
  // account moves around and signs out. A role check must not trap them.
  if (area == 'dashboard' || area == 'more' || area == 'patients' || area == 'inventory') {
    return true;
  }
  if (area == 'settings') return role == 'Admin';
  if (area == 'finance') {
    return role == 'Admin' || role == 'Viewer' || role == 'MedicalDirector';
  }
  if (area == 'directives') return role != 'Viewer';
  if (area == 'medical-reports') return role == 'Admin' || role == 'MedicalDirector';
  return roleCan(role, area);
}

/// Recording, starting, and completing lab work. Doctors order and read
/// results from the clinic; they do not run the bench.
bool roleCanManageLab(String? role) {
  return role == 'Admin' || role == 'MedicalDirector' || role == 'Lab';
}

/// Edit and delete patient records. Registration itself stays on the
/// narrower register permission.
bool roleCanManagePatients(String? role) {
  return role == 'Admin' || role == 'MedicalDirector' || role == 'Doctor' || role == 'Nurse';
}

String roleLabel(String? role, bool arabic) {
  for (final item in kRoles) {
    if (item.id == role) return arabic ? item.ar : item.en;
  }
  return role ?? '';
}

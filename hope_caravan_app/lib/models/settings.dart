import 'dart:convert';
import 'dart:typed_data';

import '../clinical/catalog.dart';
import '../data/format.dart';

const kHopeOrgId = 'org-hope';
const kSettingsId = 'default';

const kCurrencies = <String>['USD', 'SDG', 'EUR'];

const kPartnershipStatuses = <String>['Active', 'Pilot', 'Inactive'];

const kFinanceKinds = <String>['inflow', 'expense'];

class FinanceCategory {
  const FinanceCategory(this.id, this.en, this.ar);
  final String id;
  final String en;
  final String ar;
}

const kFinanceCategories = <FinanceCategory>[
  FinanceCategory('medicines', 'Medicines', 'أدوية'),
  FinanceCategory('lab_supplies', 'Lab Supplies', 'مستلزمات المختبر'),
  FinanceCategory('nutrition_rutf', 'Nutrition/RUTF', 'تغذية / RUTF'),
  FinanceCategory('logistics_fuel', 'Logistics & Fuel', 'الخدمات اللوجستية والوقود'),
  FinanceCategory('staff_allowances', 'Staff Allowances', 'بدلات العاملين'),
  FinanceCategory('equipment', 'Equipment', 'معدات'),
  FinanceCategory('partner_cofunding', 'Partner Co-funding', 'تمويل مشترك من الشريك'),
  FinanceCategory('other', 'Other', 'أخرى'),
];

const kBrandSwatches = <String>[
  '#0D47A1',
  '#1565C0',
  '#00695C',
  '#00A651',
  '#6A1B9A',
  '#C62828',
  '#E65100',
  '#37474F',
];

const kHopePrimary = '#0D47A1';
const kHopeSecondary = '#00A651';

FinanceCategory? financeCategoryById(String? id) {
  if (id == null) return null;
  for (final item in kFinanceCategories) {
    if (item.id == id) return item;
  }
  return null;
}

String financeCategoryLabel(String id, bool arabic) {
  final known = financeCategoryById(id);
  if (known == null) return id;
  return arabic ? known.ar : known.en;
}

String normalizeHex(String raw) {
  var text = raw.trim();
  if (text.startsWith('#')) text = text.substring(1);
  if (text.length != 6) return '';
  final parsed = int.tryParse(text, radix: 16);
  if (parsed == null) return '';
  return '#${text.toUpperCase()}';
}

bool validHex(String raw) => normalizeHex(raw).isNotEmpty;

Uint8List? decodeLogoData(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    final text = raw.trim();
    final payload = text.contains(',') ? text.substring(text.indexOf(',') + 1) : text;
    final bytes = base64Decode(payload);
    if (bytes.isEmpty) return null;
    return bytes;
  } catch (_) {
    return null;
  }
}

String _colorOr(String? raw, String fallback) {
  final hex = normalizeHex(raw ?? '');
  return hex.isEmpty ? fallback : hex;
}

/// An operational site the admin can enable, disable, or add.
class OperationalSite {
  const OperationalSite({
    required this.id,
    required this.en,
    required this.ar,
    required this.code,
    required this.enabled,
    this.camps = const [],
    this.hospital = '',
  });

  final String id;
  final String en;
  final String ar;
  final String code;
  final bool enabled;
  final List<String> camps;
  final String hospital;

  String label(bool arabic) {
    if (arabic) return ar.isEmpty ? en : ar;
    return en.isEmpty ? ar : en;
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'en': en,
        'ar': ar,
        'code': code,
        'enabled': enabled,
        'camps': camps,
        'hospital': hospital,
      };

  factory OperationalSite.fromJson(Map<String, Object?> json) {
    return OperationalSite(
      id: asString(json['id']) ?? '',
      en: asString(json['en']) ?? '',
      ar: asString(json['ar']) ?? '',
      code: (asString(json['code']) ?? '').toUpperCase(),
      enabled: json['enabled'] == null ? true : asBool(json['enabled']),
      camps: asStringList(json['camps']),
      hospital: asString(json['hospital']) ?? '',
    );
  }
}

List<OperationalSite> defaultDarfurSites() {
  return [
    for (final site in kSites)
      OperationalSite(
        id: site.id,
        en: site.en,
        ar: site.ar,
        code: site.code,
        enabled: true,
        camps: site.camps,
        hospital: site.hospital,
      ),
  ];
}

List<OperationalSite> decodeSites(Object? raw) {
  if (raw == null) return defaultDarfurSites();
  try {
    final decoded = raw is String ? jsonDecode(raw) : raw;
    if (decoded is! List || decoded.isEmpty) return defaultDarfurSites();
    final sites = decoded
        .whereType<Map>()
        .map((item) => OperationalSite.fromJson(item.map((key, value) => MapEntry(key.toString(), value))))
        .where((site) => site.id.isNotEmpty)
        .toList();
    return sites.isEmpty ? defaultDarfurSites() : sites;
  } catch (_) {
    return defaultDarfurSites();
  }
}

String encodeSites(List<OperationalSite> sites) => jsonEncode(sites.map((site) => site.toJson()).toList());

class SystemSettings {
  const SystemSettings({
    required this.id,
    required this.appNameEn,
    required this.appNameAr,
    required this.defaultLanguage,
    required this.sites,
    required this.moduleClinic,
    required this.modulePharmacy,
    required this.moduleLab,
    required this.moduleNutrition,
    required this.moduleReferrals,
    required this.moduleDonorReport,
    required this.epidemicAlertThreshold,
    required this.lowStockThreshold,
    required this.expiryWarningDays,
    required this.autoSyncOnWrite,
    required this.currency,
    required this.grantCode,
    required this.primaryDonor,
    required this.totalAllocatedBudget,
    required this.financialOfficer,
    required this.bankDetails,
    required this.activeOrganizationId,
    required this.updatedAt,
  });

  final String id;
  final String appNameEn;
  final String appNameAr;
  final String defaultLanguage;
  final List<OperationalSite> sites;
  final bool moduleClinic;
  final bool modulePharmacy;
  final bool moduleLab;
  final bool moduleNutrition;
  final bool moduleReferrals;
  final bool moduleDonorReport;
  final int epidemicAlertThreshold;
  final int lowStockThreshold;
  final int expiryWarningDays;
  final bool autoSyncOnWrite;
  final String currency;
  final String? grantCode;
  final String? primaryDonor;
  final double totalAllocatedBudget;
  final String? financialOfficer;
  final String? bankDetails;
  final String activeOrganizationId;
  final DateTime? updatedAt;

  factory SystemSettings.defaults({DateTime? now}) {
    return SystemSettings(
      id: kSettingsId,
      appNameEn: 'HOPE Medical Caravan',
      appNameAr: 'قافلة الأمل الطبية',
      defaultLanguage: 'ar',
      sites: defaultDarfurSites(),
      moduleClinic: true,
      modulePharmacy: true,
      moduleLab: true,
      moduleNutrition: true,
      moduleReferrals: true,
      moduleDonorReport: true,
      epidemicAlertThreshold: 5,
      lowStockThreshold: 20,
      expiryWarningDays: 60,
      autoSyncOnWrite: true,
      currency: 'USD',
      grantCode: null,
      primaryDonor: null,
      totalAllocatedBudget: 0,
      financialOfficer: null,
      bankDetails: null,
      activeOrganizationId: kHopeOrgId,
      updatedAt: now,
    );
  }

  bool moduleEnabled(String area) {
    return switch (area) {
      'clinic' => moduleClinic,
      'pharmacy' => modulePharmacy,
      'lab' => moduleLab,
      'nutrition' => moduleNutrition,
      'referrals' => moduleReferrals,
      'reports' => moduleDonorReport,
      _ => true,
    };
  }

  List<OperationalSite> get enabledSites => sites.where((site) => site.enabled).toList();

  SystemSettings copyWith({
    String? appNameEn,
    String? appNameAr,
    String? defaultLanguage,
    List<OperationalSite>? sites,
    bool? moduleClinic,
    bool? modulePharmacy,
    bool? moduleLab,
    bool? moduleNutrition,
    bool? moduleReferrals,
    bool? moduleDonorReport,
    int? epidemicAlertThreshold,
    int? lowStockThreshold,
    int? expiryWarningDays,
    bool? autoSyncOnWrite,
    String? currency,
    String? grantCode,
    String? primaryDonor,
    double? totalAllocatedBudget,
    String? financialOfficer,
    String? bankDetails,
    String? activeOrganizationId,
    DateTime? updatedAt,
    bool clearGrantCode = false,
    bool clearPrimaryDonor = false,
    bool clearFinancialOfficer = false,
    bool clearBankDetails = false,
  }) {
    return SystemSettings(
      id: id,
      appNameEn: appNameEn ?? this.appNameEn,
      appNameAr: appNameAr ?? this.appNameAr,
      defaultLanguage: defaultLanguage ?? this.defaultLanguage,
      sites: sites ?? this.sites,
      moduleClinic: moduleClinic ?? this.moduleClinic,
      modulePharmacy: modulePharmacy ?? this.modulePharmacy,
      moduleLab: moduleLab ?? this.moduleLab,
      moduleNutrition: moduleNutrition ?? this.moduleNutrition,
      moduleReferrals: moduleReferrals ?? this.moduleReferrals,
      moduleDonorReport: moduleDonorReport ?? this.moduleDonorReport,
      epidemicAlertThreshold: epidemicAlertThreshold ?? this.epidemicAlertThreshold,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      expiryWarningDays: expiryWarningDays ?? this.expiryWarningDays,
      autoSyncOnWrite: autoSyncOnWrite ?? this.autoSyncOnWrite,
      currency: currency ?? this.currency,
      grantCode: clearGrantCode ? null : (grantCode ?? this.grantCode),
      primaryDonor: clearPrimaryDonor ? null : (primaryDonor ?? this.primaryDonor),
      totalAllocatedBudget: totalAllocatedBudget ?? this.totalAllocatedBudget,
      financialOfficer: clearFinancialOfficer ? null : (financialOfficer ?? this.financialOfficer),
      bankDetails: clearBankDetails ? null : (bankDetails ?? this.bankDetails),
      activeOrganizationId: activeOrganizationId ?? this.activeOrganizationId,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'app_name_en': appNameEn,
        'app_name_ar': appNameAr,
        'default_language': defaultLanguage,
        'sites_json': encodeSites(sites),
        'module_clinic': boolInt(moduleClinic),
        'module_pharmacy': boolInt(modulePharmacy),
        'module_lab': boolInt(moduleLab),
        'module_nutrition': boolInt(moduleNutrition),
        'module_referrals': boolInt(moduleReferrals),
        'module_donor_report': boolInt(moduleDonorReport),
        'epidemic_alert_threshold': epidemicAlertThreshold,
        'low_stock_threshold': lowStockThreshold,
        'expiry_warning_days': expiryWarningDays,
        'auto_sync_on_write': boolInt(autoSyncOnWrite),
        'currency': currency,
        'grant_code': grantCode,
        'primary_donor': primaryDonor,
        'total_allocated_budget': totalAllocatedBudget,
        'financial_officer': financialOfficer,
        'bank_details': bankDetails,
        'active_organization_id': activeOrganizationId,
        'updated_at': updatedAt == null ? null : timestampIso(updatedAt!),
      };

  factory SystemSettings.fromMap(Map<String, Object?> map) {
    final language = asString(map['default_language']);
    final currency = asString(map['currency']);
    return SystemSettings(
      id: asString(map['id']) ?? kSettingsId,
      appNameEn: asString(map['app_name_en']) ?? 'HOPE Medical Caravan',
      appNameAr: asString(map['app_name_ar']) ?? 'قافلة الأمل الطبية',
      defaultLanguage: language == 'en' ? 'en' : 'ar',
      sites: decodeSites(map['sites_json']),
      moduleClinic: map['module_clinic'] == null ? true : asBool(map['module_clinic']),
      modulePharmacy: map['module_pharmacy'] == null ? true : asBool(map['module_pharmacy']),
      moduleLab: map['module_lab'] == null ? true : asBool(map['module_lab']),
      moduleNutrition: map['module_nutrition'] == null ? true : asBool(map['module_nutrition']),
      moduleReferrals: map['module_referrals'] == null ? true : asBool(map['module_referrals']),
      moduleDonorReport: map['module_donor_report'] == null ? true : asBool(map['module_donor_report']),
      epidemicAlertThreshold: asInt(map['epidemic_alert_threshold']) ?? 5,
      lowStockThreshold: asInt(map['low_stock_threshold']) ?? 20,
      expiryWarningDays: asInt(map['expiry_warning_days']) ?? 60,
      autoSyncOnWrite: map['auto_sync_on_write'] == null ? true : asBool(map['auto_sync_on_write']),
      currency: kCurrencies.contains(currency) ? currency! : 'USD',
      grantCode: asString(map['grant_code']),
      primaryDonor: asString(map['primary_donor']),
      totalAllocatedBudget: asDouble(map['total_allocated_budget']) ?? 0,
      financialOfficer: asString(map['financial_officer']),
      bankDetails: asString(map['bank_details']),
      activeOrganizationId: asString(map['active_organization_id']) ?? kHopeOrgId,
      updatedAt: parseTimestamp(map['updated_at']),
    );
  }
}

class Organization {
  const Organization({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.shortCode,
    required this.subtitleEn,
    required this.subtitleAr,
    required this.primaryColor,
    required this.secondaryColor,
    required this.logoData,
    required this.contactEmail,
    required this.contactPhone,
    required this.partnershipStatus,
    required this.showHopeCobrand,
    required this.isPrimary,
    required this.updatedAt,
  });

  final String id;
  final String nameEn;
  final String nameAr;
  final String shortCode;
  final String? subtitleEn;
  final String? subtitleAr;
  final String primaryColor;
  final String secondaryColor;
  final String? logoData;
  final String? contactEmail;
  final String? contactPhone;
  final String partnershipStatus;
  final bool showHopeCobrand;
  final bool isPrimary;
  final DateTime? updatedAt;

  factory Organization.hopeDefault({DateTime? now}) {
    return Organization(
      id: kHopeOrgId,
      nameEn: 'HOPE Medical Caravan',
      nameAr: 'قافلة الأمل الطبية',
      shortCode: 'HOPE',
      subtitleEn: 'Offline register for the Darfur caravan',
      subtitleAr: 'سجل القافلة الطبية في دارفور — يعمل بدون إنترنت',
      primaryColor: kHopePrimary,
      secondaryColor: kHopeSecondary,
      logoData: null,
      contactEmail: 'Ftoohhaja35@gmail.com',
      contactPhone: '+249 99 599 0007',
      partnershipStatus: 'Active',
      showHopeCobrand: true,
      isPrimary: true,
      updatedAt: now,
    );
  }

  String name(bool arabic) {
    if (arabic) return nameAr.isEmpty ? nameEn : nameAr;
    return nameEn.isEmpty ? nameAr : nameEn;
  }

  String? subtitle(bool arabic) {
    if (arabic) return (subtitleAr == null || subtitleAr!.isEmpty) ? subtitleEn : subtitleAr;
    return (subtitleEn == null || subtitleEn!.isEmpty) ? subtitleAr : subtitleEn;
  }

  Organization copyWith({
    String? nameEn,
    String? nameAr,
    String? shortCode,
    String? subtitleEn,
    String? subtitleAr,
    String? primaryColor,
    String? secondaryColor,
    String? logoData,
    String? contactEmail,
    String? contactPhone,
    String? partnershipStatus,
    bool? showHopeCobrand,
    bool? isPrimary,
    DateTime? updatedAt,
    bool clearLogo = false,
    bool clearSubtitleEn = false,
    bool clearSubtitleAr = false,
    bool clearEmail = false,
    bool clearPhone = false,
  }) {
    return Organization(
      id: id,
      nameEn: nameEn ?? this.nameEn,
      nameAr: nameAr ?? this.nameAr,
      shortCode: shortCode ?? this.shortCode,
      subtitleEn: clearSubtitleEn ? null : (subtitleEn ?? this.subtitleEn),
      subtitleAr: clearSubtitleAr ? null : (subtitleAr ?? this.subtitleAr),
      primaryColor: primaryColor ?? this.primaryColor,
      secondaryColor: secondaryColor ?? this.secondaryColor,
      logoData: clearLogo ? null : (logoData ?? this.logoData),
      contactEmail: clearEmail ? null : (contactEmail ?? this.contactEmail),
      contactPhone: clearPhone ? null : (contactPhone ?? this.contactPhone),
      partnershipStatus: partnershipStatus ?? this.partnershipStatus,
      showHopeCobrand: showHopeCobrand ?? this.showHopeCobrand,
      isPrimary: isPrimary ?? this.isPrimary,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'name_en': nameEn,
        'name_ar': nameAr,
        'short_code': shortCode,
        'subtitle_en': subtitleEn,
        'subtitle_ar': subtitleAr,
        'primary_color': primaryColor,
        'secondary_color': secondaryColor,
        'logo_data': logoData,
        'contact_email': contactEmail,
        'contact_phone': contactPhone,
        'partnership_status': partnershipStatus,
        'show_hope_cobrand': boolInt(showHopeCobrand),
        'is_primary': boolInt(isPrimary),
        'updated_at': updatedAt == null ? null : timestampIso(updatedAt!),
      };

  factory Organization.fromMap(Map<String, Object?> map) {
    final status = asString(map['partnership_status']);
    return Organization(
      id: asString(map['id']) ?? '',
      nameEn: asString(map['name_en']) ?? '',
      nameAr: asString(map['name_ar']) ?? '',
      shortCode: asString(map['short_code']) ?? '',
      subtitleEn: asString(map['subtitle_en']),
      subtitleAr: asString(map['subtitle_ar']),
      primaryColor: _colorOr(asString(map['primary_color']), kHopePrimary),
      secondaryColor: _colorOr(asString(map['secondary_color']), kHopeSecondary),
      logoData: asString(map['logo_data']),
      contactEmail: asString(map['contact_email']),
      contactPhone: asString(map['contact_phone']),
      partnershipStatus: kPartnershipStatuses.contains(status) ? status! : 'Active',
      showHopeCobrand: map['show_hope_cobrand'] == null ? true : asBool(map['show_hope_cobrand']),
      isPrimary: asBool(map['is_primary']),
      updatedAt: parseTimestamp(map['updated_at']),
    );
  }
}

/// Staff linked to an organization see that brand. An admin preview follows
/// the device's active organization so the switcher on this phone is visible.
Organization resolveBranding({
  required List<Organization> organizations,
  required String? deviceOrganizationId,
  String? userOrganizationId,
  bool adminUsesDevice = false,
}) {
  Organization? find(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final org in organizations) {
      if (org.id == id) return org;
    }
    return null;
  }

  Organization fallback() {
    for (final org in organizations) {
      if (org.isPrimary) return org;
    }
    if (organizations.isNotEmpty) return organizations.first;
    return Organization.hopeDefault();
  }

  if (adminUsesDevice) {
    return find(deviceOrganizationId) ?? fallback();
  }
  return find(userOrganizationId) ?? find(deviceOrganizationId) ?? fallback();
}

class FinancialRecord {
  const FinancialRecord({
    required this.id,
    required this.kind,
    required this.category,
    required this.amount,
    required this.currency,
    required this.recordDate,
    required this.site,
    required this.organizationId,
    required this.partnerName,
    required this.referenceNo,
    required this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String kind;
  final String category;
  final double amount;
  final String currency;
  final String recordDate;
  final String? site;
  final String? organizationId;
  final String? partnerName;
  final String? referenceNo;
  final String? notes;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isInflow => kind == 'inflow';
  bool get isExpense => kind == 'expense';

  Map<String, Object?> toMap() => {
        'id': id,
        'kind': kind,
        'category': category,
        'amount': amount,
        'currency': currency,
        'record_date': recordDate,
        'site': site,
        'organization_id': organizationId,
        'partner_name': partnerName,
        'reference_no': referenceNo,
        'notes': notes,
        'created_at': createdAt == null ? null : timestampIso(createdAt!),
        'updated_at': updatedAt == null ? null : timestampIso(updatedAt!),
      };

  factory FinancialRecord.fromMap(Map<String, Object?> map) {
    final kind = asString(map['kind']);
    final currency = asString(map['currency']);
    return FinancialRecord(
      id: asString(map['id']) ?? '',
      kind: kFinanceKinds.contains(kind) ? kind! : 'expense',
      category: asString(map['category']) ?? 'other',
      amount: asDouble(map['amount']) ?? 0,
      currency: kCurrencies.contains(currency) ? currency! : 'USD',
      recordDate: asString(map['record_date']) ?? '',
      site: asString(map['site']),
      organizationId: asString(map['organization_id']),
      partnerName: asString(map['partner_name']),
      referenceNo: asString(map['reference_no']),
      notes: asString(map['notes']),
      createdAt: parseTimestamp(map['created_at']),
      updatedAt: parseTimestamp(map['updated_at']),
    );
  }
}

class FinancialSummary {
  const FinancialSummary({
    required this.currency,
    required this.allocated,
    required this.grantsReceived,
    required this.spent,
    required this.remaining,
    required this.burnRatePercent,
    required this.expenseByCategory,
    required this.hasData,
  });

  final String currency;
  final double allocated;
  final double grantsReceived;
  final double spent;
  final double remaining;
  final double burnRatePercent;
  final Map<String, double> expenseByCategory;
  final bool hasData;
}

/// Budget position in one currency.
///
/// Remaining balance and burn rate use the allocated budget when it is set,
/// and the grants received when no allocation has been entered. Ledger rows
/// in another currency are left out so SDG is never added to USD.
FinancialSummary summarizeFinances({
  required double allocated,
  required String currency,
  required List<FinancialRecord> records,
}) {
  final same = records.where((row) => row.currency == currency);
  var grants = 0.0;
  var spent = 0.0;
  final byCategory = <String, double>{};
  for (final row in same) {
    if (row.isInflow) {
      grants += row.amount;
    } else {
      spent += row.amount;
      byCategory[row.category] = (byCategory[row.category] ?? 0) + row.amount;
    }
  }
  final base = allocated > 0 ? allocated : grants;
  final remaining = base - spent;
  final burn = base <= 0 ? 0.0 : (spent / base) * 100;
  return FinancialSummary(
    currency: currency,
    allocated: allocated,
    grantsReceived: grants,
    spent: spent,
    remaining: remaining,
    burnRatePercent: burn,
    expenseByCategory: byCategory,
    hasData: allocated > 0 || same.isNotEmpty,
  );
}

import '../data/format.dart';

const kDirectiveRoles = <String>['All', 'Doctor', 'Nurse', 'Pharmacist', 'Lab'];
const kDirectivePriorities = <String>['Normal', 'Urgent', 'Emergency'];
const kDirectiveStatuses = <String>['Open', 'Acknowledged', 'Completed'];

class MedicalDirective {
  const MedicalDirective({
    required this.id,
    required this.title,
    required this.body,
    required this.targetRole,
    required this.targetSite,
    required this.priority,
    required this.status,
    required this.authorId,
    required this.statusNote,
    required this.acknowledgedBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String body;
  final String targetRole;
  final String targetSite;
  final String priority;
  final String status;
  final String? authorId;
  final String? statusNote;
  final String? acknowledgedBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isOpen => status == 'Open';

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'body': body,
        'target_role': targetRole,
        'target_site': targetSite,
        'priority': priority,
        'status': status,
        'author_id': authorId,
        'status_note': statusNote,
        'acknowledged_by': acknowledgedBy,
        'created_at': createdAt == null ? null : timestampIso(createdAt!),
        'updated_at': updatedAt == null ? null : timestampIso(updatedAt!),
      };

  factory MedicalDirective.fromMap(Map<String, Object?> map) {
    final role = asString(map['target_role']);
    final priority = asString(map['priority']);
    final status = asString(map['status']);
    return MedicalDirective(
      id: asString(map['id']) ?? '',
      title: asString(map['title']) ?? '',
      body: asString(map['body']) ?? '',
      targetRole: kDirectiveRoles.contains(role) ? role! : 'All',
      targetSite: asString(map['target_site']) ?? 'All',
      priority: kDirectivePriorities.contains(priority) ? priority! : 'Normal',
      status: kDirectiveStatuses.contains(status) ? status! : 'Open',
      authorId: asString(map['author_id']),
      statusNote: asString(map['status_note']),
      acknowledgedBy: asString(map['acknowledged_by']),
      createdAt: parseTimestamp(map['created_at']),
      updatedAt: parseTimestamp(map['updated_at']),
    );
  }
}

class MedicalReport {
  const MedicalReport({
    required this.id,
    required this.title,
    required this.site,
    required this.periodStart,
    required this.periodEnd,
    required this.clinicalLoad,
    required this.epidemicWarnings,
    required this.drugShortages,
    required this.labTurnaround,
    required this.referralBottlenecks,
    required this.recommendations,
    required this.authorId,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String site;
  final String? periodStart;
  final String? periodEnd;
  final String? clinicalLoad;
  final String? epidemicWarnings;
  final String? drugShortages;
  final String? labTurnaround;
  final String? referralBottlenecks;
  final String? recommendations;
  final String? authorId;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'site': site,
        'period_start': periodStart,
        'period_end': periodEnd,
        'clinical_load': clinicalLoad,
        'epidemic_warnings': epidemicWarnings,
        'drug_shortages': drugShortages,
        'lab_turnaround': labTurnaround,
        'referral_bottlenecks': referralBottlenecks,
        'recommendations': recommendations,
        'author_id': authorId,
        'created_at': createdAt == null ? null : timestampIso(createdAt!),
        'updated_at': updatedAt == null ? null : timestampIso(updatedAt!),
      };

  factory MedicalReport.fromMap(Map<String, Object?> map) {
    return MedicalReport(
      id: asString(map['id']) ?? '',
      title: asString(map['title']) ?? '',
      site: asString(map['site']) ?? 'All',
      periodStart: asString(map['period_start']),
      periodEnd: asString(map['period_end']),
      clinicalLoad: asString(map['clinical_load']),
      epidemicWarnings: asString(map['epidemic_warnings']),
      drugShortages: asString(map['drug_shortages']),
      labTurnaround: asString(map['lab_turnaround']),
      referralBottlenecks: asString(map['referral_bottlenecks']),
      recommendations: asString(map['recommendations']),
      authorId: asString(map['author_id']),
      createdAt: parseTimestamp(map['created_at']),
      updatedAt: parseTimestamp(map['updated_at']),
    );
  }
}

/// Who should see a directive on their dashboard.
///
/// Admins and the General Medical Director see every directive. A viewer does
/// not. Other roles see orders for their department (or all departments) at
/// their site (or every site).
bool directiveVisibleTo({
  required String? role,
  required String? site,
  required MedicalDirective directive,
}) {
  if (role == null || role.isEmpty) return false;
  if (role == 'Admin' || role == 'MedicalDirector') return true;
  if (role == 'Viewer') return false;
  final roleOk = directive.targetRole == 'All' || directive.targetRole == role;
  final siteOk = directive.targetSite == 'All' || site == 'All' || directive.targetSite == site;
  return roleOk && siteOk;
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../clinical/catalog.dart';
import '../clinical/lab_workflow.dart';
import '../models/records.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_chrome.dart';
import '../widgets/hope_widgets.dart';

class LabScreen extends StatelessWidget {
  const LabScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return ModuleFrame(
      titleEn: 'Laboratory',
      titleAr: 'المختبر',
      subtitle: app.tr('Lab workbench', 'منصة المختبر'),
      child: const _LabBody(),
    );
  }
}

class _LabBody extends StatefulWidget {
  const _LabBody();

  @override
  State<_LabBody> createState() => _LabBodyState();
}

class _LabBodyState extends State<_LabBody> {
  String _bucket = 'pending';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final rows = app.labWorklist.where((row) => labBucket(row.request.status) == _bucket).toList();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        const _LabIntro(),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final item in const [('pending', 'Pending', 'المعلقة'), ('in_progress', 'In progress', 'قيد الفحص'), ('completed', 'Completed', 'المكتملة')])
              ChoiceChip(
                label: Text(app.tr(item.$2, item.$3)),
                selected: _bucket == item.$1,
                onSelected: (_) => setState(() => _bucket = item.$1),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty) Text(app.tr('Nothing in this list.', 'لا يوجد شيء في هذه القائمة.')),
        for (final row in rows) _OrderCard(visit: row.visit, request: row.request),
      ],
    );
  }
}

class _LabIntro extends StatelessWidget {
  const _LabIntro();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final manage = app.canManageLab;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if ((app.bannerEn ?? '').isNotEmpty) HopeBanner(text: bannerText(app), onClose: app.clearBanner),
        Text(
          manage
              ? app.tr(
                  'You can view this site\'s orders, start a test, enter results, add a walk-in order, mark it completed for the doctor, and acknowledge lab directives.',
                  'يمكنك عرض طلبات موقعك، وبدء الفحص، وإدخال النتائج، وإضافة طلب حضور مباشر، وتعليمه مكتملاً للطبيب، والإقرار بتوجيهات المختبر.',
                )
              : app.tr('Results are read only here. The lab technician records them.', 'النتائج للعرض هنا. فني المختبر يسجلها.'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _count(app.tr('Pending', 'المعلقة'), '${app.labCount('pending')}', HopeColors.yellow),
            _count(app.tr('In progress', 'قيد الفحص'), '${app.labCount('in_progress')}', HopeColors.blue),
            _count(app.tr('Completed', 'المكتملة'), '${app.labCount('completed')}', HopeColors.greenDark),
          ],
        ),
        if (manage) ...[
          const SizedBox(height: 10),
          HopePillButton(
            label: app.tr('New walk-in order / طلب حضور مباشر', 'طلب حضور مباشر / New walk-in order'),
            color: Theme.of(context).colorScheme.primary,
            icon: Icons.add,
            onPressed: () => showLabOrderDialog(context),
          ),
        ],
        const SizedBox(height: 12),
        const _LabDirectives(),
      ],
    );
  }

  Widget _count(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text('$label  $value', style: TextStyle(color: color, fontWeight: FontWeight.w800)),
    );
  }
}

class _LabDirectives extends StatelessWidget {
  const _LabDirectives();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final rows = app.directivesForCurrentUser().where((row) {
      final lab = row.targetRole == 'Lab' || row.targetRole == 'All';
      return lab && row.status != 'Completed';
    }).toList();
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(app.tr('Lab directives', 'توجيهات المختبر')),
        for (final row in rows.take(4))
          Card(
            child: ListTile(
              title: Text(row.title, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${row.priority} · ${row.body}'),
              trailing: row.status == 'Open' && app.can('directives')
                  ? TextButton(
                      onPressed: () => app.acknowledgeDirective(
                        id: row.id,
                        status: 'Acknowledged',
                        note: app.tr('Seen in the laboratory', 'شوهد في المختبر'),
                      ),
                      child: Text(app.tr('Acknowledge', 'علم')),
                    )
                  : Text(row.status),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(onPressed: () => app.openSection('directives'), child: Text(app.tr('All directives', 'كل التوجيهات'))),
        ),
      ],
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.visit, required this.request});

  final VisitRec visit;
  final LabReq request;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final patient = app.patientById(visit.patientId);
    final triage = app.triageFor(visit);
    final color = switch (visit.triageColor) {
      'red' => HopeColors.red,
      'yellow' => HopeColors.yellow,
      _ => HopeColors.green,
    };
    final known = _known(request.testType);
    final result = _resultFor(app);
    final note = decodeLabNote(result?.notes);
    final manage = app.canManageLab;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(width: 8, height: 36, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6))),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(patient?.displayName(app.arabic) ?? visit.patientId, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${patient?.id ?? visit.patientId} · ${app.tr('Doctor', 'الطبيب')}: ${app.personName(visit.doctorId)}'),
                    ],
                  ),
                ),
                TriageBadge(result: triage, arabic: app.arabic),
              ],
            ),
            const SizedBox(height: 8),
            Text(known == null ? request.testType : (app.arabic ? known.ar : known.en), style: const TextStyle(fontWeight: FontWeight.w800)),
            if (result != null) ...[
              Text('${result.result} ${result.unit ?? ''}'.trim()),
              if (note.flag != kFlagNormal)
                Text(note.flag, style: TextStyle(color: note.flag == kFlagCritical ? HopeColors.red : HopeColors.yellow, fontWeight: FontWeight.w800)),
              if (note.text.isNotEmpty) Text(note.text),
            ],
            if (manage && labBucket(request.status) == 'pending')
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => app.startLab(visitId: visit.id, testType: request.testType),
                  child: Text(app.tr('Start', 'بدء')),
                ),
              ),
            if (manage && labBucket(request.status) == 'in_progress')
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton(
                  onPressed: () => _enterResult(context, app),
                  child: Text(app.tr('Enter result', 'إدخال النتيجة')),
                ),
              ),
          ],
        ),
      ),
    );
  }

  LabResult? _resultFor(AppController app) {
    for (final lab in app.labsFor(visit.id)) {
      if (lab.testType == request.testType) return lab;
    }
    return null;
  }

  Future<void> _enterResult(BuildContext context, AppController app) async {
    final known = _known(request.testType);
    final controller = TextEditingController();
    var qual = 'Negative';
    var flag = kFlagNormal;
    final notes = TextEditingController();
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: StatefulBuilder(
            builder: (context, setState) {
              final alert = request.testType == 'Hemoglobin' ? hemoglobinAlert(controller.text) : null;
              final shownFlag = alert != null && labFlagRank(alert.flag) > labFlagRank(flag) ? alert.flag : flag;
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(app.tr('Result', 'النتيجة'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                    const SizedBox(height: 8),
                    if (known?.qualitative == true)
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(label: Text(app.tr('Positive', 'موجب')), selected: qual == 'Positive', onSelected: (_) => setState(() => qual = 'Positive')),
                          ChoiceChip(label: Text(app.tr('Negative', 'سالب')), selected: qual == 'Negative', onSelected: (_) => setState(() => qual = 'Negative')),
                        ],
                      )
                    else
                      TextField(
                        controller: controller,
                        keyboardType: known == null ? TextInputType.text : const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(labelText: known == null ? app.tr('Result', 'النتيجة') : '${app.tr('Result', 'النتيجة')} (${known.unit})'),
                      ),
                    if (alert != null) ...[
                      const SizedBox(height: 8),
                      Text(app.arabic ? alert.messageAr : alert.messageEn, style: const TextStyle(color: HopeColors.red, fontWeight: FontWeight.w800)),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final item in [kFlagNormal, kFlagAbnormal, kFlagCritical])
                          ChoiceChip(
                            label: Text(app.tr(_flagEn(item), _flagAr(item))),
                            selected: shownFlag == item,
                            onSelected: (_) => setState(() => flag = item),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(controller: notes, decoration: InputDecoration(labelText: app.tr('Technician notes', 'ملاحظات الفني'))),
                    const SizedBox(height: 12),
                    HopePillButton(
                      label: app.tr('Mark completed / اكتمل', 'اكتمل / Mark completed'),
                      color: HopeColors.green,
                      onPressed: () => Navigator.pop(context, true),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
    final resultText = known?.qualitative == true ? qual : controller.text.trim();
    final noteText = notes.text;
    final chosenFlag = flag;
    controller.dispose();
    notes.dispose();
    if (saved != true || !context.mounted) return;
    await app.saveLab(
      visitId: visit.id,
      testType: request.testType,
      result: resultText,
      unit: known?.unit ?? '',
      flag: chosenFlag,
      notes: noteText,
    );
  }
}

LabTestDef? _known(String id) {
  for (final test in kLabTests) {
    if (test.id == id) return test;
  }
  return null;
}

String _flagEn(String flag) => switch (flag) {
      kFlagCritical => 'Critical',
      kFlagAbnormal => 'Abnormal',
      _ => 'Normal',
    };

String _flagAr(String flag) => switch (flag) {
      kFlagCritical => 'حرج',
      kFlagAbnormal => 'غير طبيعي',
      _ => 'طبيعي',
    };

Future<void> showLabOrderDialog(BuildContext context) async {
  final app = context.read<AppController>();
  final search = TextEditingController();
  final custom = TextEditingController();
  String query = '';
  String? patientId;
  final selected = <String>{};
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setState) {
          final patients = app.search(query).take(8).toList();
          return AlertDialog(
            title: Text(app.tr('Walk-in lab order', 'طلب مختبر حضور مباشر')),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: search,
                      onChanged: (value) => setState(() => query = value),
                      decoration: InputDecoration(labelText: app.tr('Find a patient', 'بحث عن مريض')),
                    ),
                    for (final patient in patients)
                      ListTile(
                        selected: patient.id == patientId,
                        title: Text(patient.displayName(app.arabic)),
                        subtitle: Text(patient.id),
                        onTap: () => setState(() => patientId = patient.id),
                      ),
                    const SizedBox(height: 8),
                    for (final test in kLabTests)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: selected.contains(test.id),
                        title: Text(app.arabic ? test.ar : test.en),
                        onChanged: (on) => setState(() => on == true ? selected.add(test.id) : selected.remove(test.id)),
                      ),
                    TextField(controller: custom, decoration: InputDecoration(labelText: app.tr('Custom test', 'فحص آخر'))),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: Text(app.tr('Cancel', 'إلغاء'))),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(app.tr('Create', 'إنشاء'))),
            ],
          );
        },
      );
    },
  );
  final id = patientId;
  final extra = custom.text.trim();
  search.dispose();
  custom.dispose();
  if (ok != true || id == null) return;
  final tests = [...selected];
  if (extra.isNotEmpty) tests.add(extra);
  if (!context.mounted) return;
  await context.read<AppController>().orderWalkInLab(patientId: id, tests: tests);
}

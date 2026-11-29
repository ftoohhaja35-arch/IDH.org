import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/medical.dart';
import '../state/app_controller.dart';
import '../widgets/hope_chrome.dart';

class DirectivesScreen extends StatelessWidget {
  const DirectivesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final rows = app.directivesForCurrentUser();
    return ModuleFrame(
      titleEn: 'Directives',
      titleAr: 'التوجيهات',
      child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Text(app.tr('Medical directives', 'التوجيهات الطبية'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (app.canIssueDirectives)
          FilledButton.icon(
            onPressed: () => _compose(context, app),
            icon: const Icon(Icons.campaign_outlined),
            label: Text(app.tr('New directive', 'توجيه جديد')),
          ),
        const SizedBox(height: 8),
        if (rows.isEmpty) Text(app.tr('No directives for you.', 'لا توجد توجيهات لك.')),
        for (final row in rows) _tile(context, app, row),
      ],
    ),
    );
  }

  Widget _tile(BuildContext context, AppController app, MedicalDirective row) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${row.priority} · ${row.status}', style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(row.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(row.body),
            Text('${row.targetRole} · ${row.targetSite}', style: const TextStyle(color: Color(0xFF5C6B80))),
            if ((row.statusNote ?? '').isNotEmpty) Text(row.statusNote!),
            const SizedBox(height: 8),
            if (row.status != 'Completed')
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => _reply(context, app, row, 'Acknowledged'),
                    child: Text(app.tr('Acknowledge', 'علم')),
                  ),
                  OutlinedButton(
                    onPressed: () => _reply(context, app, row, 'Completed'),
                    child: Text(app.tr('Complete', 'اكتمل')),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _reply(BuildContext context, AppController app, MedicalDirective row, String status) async {
    final note = TextEditingController(text: row.statusNote ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(app.tr('Status note', 'ملاحظة الحالة')),
        content: TextField(controller: note, decoration: InputDecoration(labelText: app.tr('Short note', 'ملاحظة قصيرة'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(app.tr('Cancel', 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(app.tr('Save', 'حفظ'))),
        ],
      ),
    );
    final text = note.text;
    note.dispose();
    if (ok == true) {
      await app.acknowledgeDirective(id: row.id, status: status, note: text);
    }
  }

  Future<void> _compose(BuildContext context, AppController app) async {
    final saved = await showDialog<MedicalDirective>(
      context: context,
      builder: (context) => _ComposeDirective(app: app),
    );
    if (saved != null) await app.saveDirective(saved);
  }
}

class _ComposeDirective extends StatefulWidget {
  const _ComposeDirective({required this.app});
  final AppController app;

  @override
  State<_ComposeDirective> createState() => _ComposeDirectiveState();
}

class _ComposeDirectiveState extends State<_ComposeDirective> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  String _role = 'All';
  String _site = 'All';
  String _priority = 'Normal';

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return AlertDialog(
      title: Text(app.tr('Official directive', 'توجيه رسمي')),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: _title, decoration: InputDecoration(labelText: app.tr('Title', 'العنوان'))),
              const SizedBox(height: 8),
              TextField(controller: _body, minLines: 3, maxLines: 6, decoration: InputDecoration(labelText: app.tr('Message', 'الرسالة'))),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: InputDecoration(labelText: app.tr('Department', 'القسم')),
                items: [
                  DropdownMenuItem(value: 'All', child: Text(app.tr('All departments', 'كل الأقسام'))),
                  DropdownMenuItem(value: 'Doctor', child: Text(app.tr('Doctors', 'الأطباء'))),
                  DropdownMenuItem(value: 'Nurse', child: Text(app.tr('Nurses', 'التمريض'))),
                  DropdownMenuItem(value: 'Pharmacist', child: Text(app.tr('Pharmacy', 'الصيدلية'))),
                  DropdownMenuItem(value: 'Lab', child: Text(app.tr('Laboratory', 'المختبر'))),
                ],
                onChanged: (value) => setState(() => _role = value ?? 'All'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _site,
                decoration: InputDecoration(labelText: app.tr('Site', 'الموقع')),
                items: [
                  DropdownMenuItem(value: 'All', child: Text(app.tr('All sites', 'كل المواقع'))),
                  for (final site in app.operationalSites)
                    DropdownMenuItem(value: site.id, child: Text(site.label(app.arabic))),
                ],
                onChanged: (value) => setState(() => _site = value ?? 'All'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _priority,
                decoration: InputDecoration(labelText: app.tr('Priority', 'الأولوية')),
                items: [
                  for (final item in kDirectivePriorities) DropdownMenuItem(value: item, child: Text(item)),
                ],
                onChanged: (value) => setState(() => _priority = value ?? 'Normal'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(app.tr('Cancel', 'إلغاء'))),
        FilledButton(
          onPressed: () {
            Navigator.pop(
              context,
              MedicalDirective(
                id: '',
                title: _title.text,
                body: _body.text,
                targetRole: _role,
                targetSite: _site,
                priority: _priority,
                status: 'Open',
                authorId: app.user?.id,
                statusNote: null,
                acknowledgedBy: null,
                createdAt: null,
                updatedAt: null,
              ),
            );
          },
          child: Text(app.tr('Send', 'إرسال')),
        ),
      ],
    );
  }
}

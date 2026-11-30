import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../models/records.dart';
import '../services/pdf_report.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_widgets.dart';

class PatientCardActions extends StatelessWidget {
  const PatientCardActions({super.key, required this.patient});

  final Patient patient;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        IconButton(
          key: Key('patient-qr-${patient.id}'),
          tooltip: app.tr('QR card', 'بطاقة QR'),
          onPressed: () => showPatientQr(context, patient),
          icon: const Icon(Icons.qr_code_2),
        ),
        if (app.canManagePatients) ...[
          IconButton(
            key: Key('patient-edit-${patient.id}'),
            tooltip: app.tr('Edit', 'تعديل'),
            onPressed: () => showPatientEditor(context, patient),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            key: Key('patient-delete-${patient.id}'),
            tooltip: app.tr('Delete', 'حذف'),
            onPressed: () => confirmDeletePatient(context, patient),
            icon: const Icon(Icons.delete_outline, color: HopeColors.red),
          ),
        ],
      ],
    );
  }
}

Future<void> showPatientQr(BuildContext context, Patient patient) async {
  final app = context.read<AppController>();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      content: SizedBox(
        width: 520,
        child: PatientQrCard(
          name: patient.fullName,
          nameEn: patient.fullNameEn,
          id: patient.id,
          meta: '${patient.ageLabel(app.arabic)} · ${patient.gender ?? ''} · ${patient.location ?? ''}',
          payload: patient.qrCode,
          logoBytes: app.customLogoBytes,
          accent: app.brandPrimary,
          orgName: app.brandName,
        ),
      ),
      actions: [
        if (app.canManagePatients)
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              if (!context.mounted) return;
              await showPatientEditor(context, patient);
            },
            child: Text(app.tr('Edit', 'تعديل')),
          ),
        if (app.canManagePatients)
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              if (!context.mounted) return;
              await confirmDeletePatient(context, patient);
            },
            child: Text(app.tr('Delete', 'حذف')),
          ),
        TextButton(
          onPressed: () async {
            final logo = app.reportLogoBytes;
            if (logo == null) return;
            final org = app.brandingOrganization;
            final bytes = await buildPatientCardPdf(
              logoBytes: logo,
              data: PatientCardData(
                id: patient.id,
                name: patient.fullName,
                nameEn: patient.fullNameEn,
                ageLabel: patient.ageLabel(false),
                gender: patient.gender ?? '',
                site: patient.location ?? '',
                qrPayload: patient.qrCode,
                orgName: org.name(false),
                primaryHex: org.primaryColor,
                showHopeCobrand: org.showHopeCobrand,
              ),
            );
            await Printing.layoutPdf(onLayout: (_) async => bytes, name: '${patient.id}.pdf');
          },
          child: Text(app.tr('Print card', 'طباعة الكرت')),
        ),
        FilledButton(onPressed: () => Navigator.pop(dialogContext), child: Text(app.tr('Close', 'إغلاق'))),
      ],
    ),
  );
}

Future<void> confirmDeletePatient(BuildContext context, Patient patient) async {
  final app = context.read<AppController>();
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(app.tr('Delete patient', 'حذف المريض')),
      content: Text(
        app.tr(
          'Delete ${patient.displayName(false)} (${patient.id})? Visits, labs and referrals for this patient will be removed.',
          'حذف ${patient.displayName(true)} (${patient.id})؟ ستُحذف الزيارات والفحوصات والإحالات المرتبطة.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(app.tr('Cancel', 'إلغاء'))),
        FilledButton(
          key: const Key('confirm-delete-patient'),
          style: FilledButton.styleFrom(backgroundColor: HopeColors.red),
          onPressed: () => Navigator.pop(context, true),
          child: Text(app.tr('Delete', 'حذف')),
        ),
      ],
    ),
  );
  if (yes == true && context.mounted) {
    await context.read<AppController>().deletePatient(patient.id);
  }
}

Future<void> showPatientEditor(BuildContext context, Patient patient) {
  return showDialog<void>(
    context: context,
    builder: (context) => PatientEditorDialog(patientId: patient.id),
  );
}

class PatientEditorDialog extends StatefulWidget {
  const PatientEditorDialog({super.key, required this.patientId});

  final String patientId;

  @override
  State<PatientEditorDialog> createState() => _PatientEditorDialogState();
}

class _PatientEditorDialogState extends State<PatientEditorDialog> {
  late final TextEditingController _nameAr;
  late final TextEditingController _nameEn;
  late final TextEditingController _age;
  late final TextEditingController _months;
  late final TextEditingController _phone;
  late final TextEditingController _notes;
  late String _gender;
  late String _site;
  String? _photo;
  var _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    final app = context.read<AppController>();
    final patient = app.patientById(widget.patientId);
    _nameAr = TextEditingController(text: patient?.fullName ?? '');
    _nameEn = TextEditingController(text: patient?.fullNameEn ?? '');
    _age = TextEditingController(text: patient?.age?.toString() ?? '');
    _months = TextEditingController(text: patient?.ageMonths?.toString() ?? '');
    _phone = TextEditingController(text: patient?.phone ?? '');
    _notes = TextEditingController(text: app.clinicalNotesFor(widget.patientId));
    _gender = patient?.gender == 'Male' ? 'Male' : 'Female';
    final sites = app.operationalSites.map((site) => site.id).toSet();
    _site = sites.contains(patient?.location) ? patient!.location! : (sites.isEmpty ? 'Tawila' : app.operationalSites.first.id);
    _photo = patient?.photoUrl;
    _ready = true;
  }

  @override
  void dispose() {
    if (_ready) {
      _nameAr.dispose();
      _nameEn.dispose();
      _age.dispose();
      _months.dispose();
      _phone.dispose();
      _notes.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    if (!_ready) return const SizedBox.shrink();
    return AlertDialog(
      title: Text(app.tr('Edit patient', 'تعديل المريض')),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(key: const Key('patient-name-ar'), controller: _nameAr, decoration: InputDecoration(labelText: app.tr('Name', 'الاسم'))),
              const SizedBox(height: 8),
              TextField(key: const Key('patient-name-en'), controller: _nameEn, decoration: InputDecoration(labelText: app.tr('Name in English', 'الاسم بالإنجليزية'))),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: TextField(key: const Key('patient-age'), controller: _age, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: app.tr('Age', 'العمر')))),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: _months, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: app.tr('Months', 'بالأشهر')))),
                ],
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('gender-$_gender'),
                initialValue: _gender,
                decoration: InputDecoration(labelText: app.tr('Gender', 'الجنس')),
                items: [
                  DropdownMenuItem(value: 'Male', child: Text(app.tr('Male', 'ذكر'))),
                  DropdownMenuItem(value: 'Female', child: Text(app.tr('Female', 'أنثى'))),
                ],
                onChanged: (value) => setState(() => _gender = value ?? 'Female'),
              ),
              const SizedBox(height: 8),
              TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: app.tr('Phone', 'الهاتف'))),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('site-$_site'),
                initialValue: _site,
                decoration: InputDecoration(labelText: app.tr('Site', 'الموقع')),
                items: [
                  for (final site in app.operationalSites) DropdownMenuItem(value: site.id, child: Text(site.label(app.arabic))),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _site = value);
                },
              ),
              const SizedBox(height: 8),
              TextField(key: const Key('patient-notes'), controller: _notes, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: app.tr('Notes', 'ملاحظات'))),
              if ((_photo ?? '').isNotEmpty)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(onPressed: () => setState(() => _photo = ''), child: Text(app.tr('Remove photo', 'حذف الصورة'))),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(app.tr('Cancel', 'إلغاء'))),
        FilledButton(
          key: const Key('patient-save'),
          onPressed: () async {
            final saved = await app.updatePatient({
              'id': widget.patientId,
              'nameAr': _nameAr.text,
              'nameEn': _nameEn.text,
              'gender': _gender,
              'site': _site,
              'age': int.tryParse(_age.text.trim()),
              'ageMonths': int.tryParse(_months.text.trim()),
              'phone': _phone.text,
              'photo': _photo,
              'notes': _notes.text,
            });
            if (saved && context.mounted) Navigator.pop(context);
          },
          child: Text(app.tr('Save', 'حفظ')),
        ),
      ],
    );
  }
}

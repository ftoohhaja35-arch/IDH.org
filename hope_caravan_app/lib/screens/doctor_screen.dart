import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../algorithms/clinical_decision_support.dart';
import '../clinical/catalog.dart';
import '../models/records.dart';
import '../state/app_controller.dart';
import '../clinical/lab_workflow.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_chrome.dart';
import '../widgets/hope_widgets.dart';
import 'patient_actions.dart';

class DoctorScreen extends StatelessWidget {
  const DoctorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final queue = app.doctorQueue;
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final queuePane = _Queue(app: app, queue: queue);
    final detail = app.openVisitId == null
        ? ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const SizedBox(height: 80),
              Center(child: Text(app.tr('Choose a patient from the queue.', 'اختر مريضاً من قائمة الانتظار.'))),
            ],
          )
        : ConsultationPane(visitId: app.openVisitId!, showHeader: !wide);
    final refreshedQueue = HopeRefresh(child: queuePane);
    final clinic = Column(
      children: [
        HopeModuleHeader(
          titleEn: 'Clinic',
          titleAr: 'العيادة',
          onBack: () => app.openSection('dashboard'),
        ),
        Expanded(
          child: wide
              ? Row(
                  children: [
                    SizedBox(width: 340, child: refreshedQueue),
                    const VerticalDivider(width: 1),
                    Expanded(child: detail),
                  ],
                )
              : refreshedQueue,
        ),
      ],
    );
    if (!wide && app.openVisitId != null) return detail;
    return clinic;
  }
}

class _Queue extends StatelessWidget {
  const _Queue({required this.app, required this.queue});
  final AppController app;
  final List<VisitRec> queue;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        SectionTitle(app.tr('Queue by urgency', 'الترتيب حسب الخطورة')),
        if (queue.isEmpty) Text(app.tr('No one is waiting.', 'لا يوجد مرضى في الانتظار.')),
        for (final visit in queue)
          _QueueTile(app: app, visit: visit),
        if (app.can('referrals')) ...[
        const SizedBox(height: 12),
        SectionTitle(app.tr('Open referrals', 'إحالات مفتوحة')),
        for (final referral in app.openReferrals.take(8))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(referral.hospitalName),
            subtitle: Text(referral.reason, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: app.can('referrals')
                ? DropdownButton<String>(
                    value: referral.status,
                    items: const [
                      DropdownMenuItem(value: 'Pending', child: Text('Pending')),
                      DropdownMenuItem(value: 'Arrived', child: Text('Arrived')),
                      DropdownMenuItem(value: 'Completed', child: Text('Completed')),
                      DropdownMenuItem(value: 'Escalated', child: Text('Escalated')),
                    ],
                    onChanged: (value) {
                      if (value != null) app.setReferral(referral.id, value);
                    },
                  )
                : Text(referral.status),
          ),
        ],
      ],
    );
  }
}

class _QueueTile extends StatelessWidget {
  const _QueueTile({required this.app, required this.visit});
  final AppController app;
  final VisitRec visit;

  @override
  Widget build(BuildContext context) {
    final patient = app.patientById(visit.patientId);
    final triage = app.triageFor(visit);
    final unacked = app.labsFor(visit.id).any((lab) => !lab.acknowledged);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          ListTile(
            onTap: () => app.openVisit(visit.id),
            title: Text(patient?.displayName(app.arabic) ?? visit.patientId, style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('${patient?.ageLabel(app.arabic) ?? ''} · ${visit.id}'),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                TriageBadge(result: triage, arabic: app.arabic),
                if (unacked)
                  Text(app.tr('New lab', 'مختبر جديد'), style: const TextStyle(color: HopeColors.blue, fontSize: 11, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          if (patient != null) PatientCardActions(patient: patient),
        ],
      ),
    );
  }
}

class ConsultationPane extends StatefulWidget {
  const ConsultationPane({super.key, required this.visitId, this.showHeader = true});
  final String visitId;
  final bool showHeader;

  @override
  State<ConsultationPane> createState() => _ConsultationPaneState();
}

class _ConsultationPaneState extends State<ConsultationPane> {
  final _treatment = TextEditingController();
  final _notes = TextEditingController();
  final _reason = TextEditingController();
  final _hr = TextEditingController();
  final _spo2 = TextEditingController();
  String? _icd;
  List<String> _symptoms = [];
  List<String> _danger = [];
  List<String> _labs = [];
  List<RxLine> _lines = [];
  bool _refer = false;
  String _hospital = '';
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(ConsultationPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visitId != widget.visitId) {
      _loaded = false;
      _load();
    }
  }

  void _load() {
    if (_loaded) return;
    final app = context.read<AppController>();
    final visit = app.visitById(widget.visitId);
    if (visit == null) return;
    _loaded = true;
    _icd = visit.icd10Code;
    _symptoms = [...visit.symptoms];
    _danger = [...visit.dangerSigns];
    _labs = visit.labRequests.map((req) => req.testType).toList();
    _lines = [...visit.prescriptions];
    _treatment.text = visit.treatment ?? '';
    final vitals = splitVitals(visit.notes);
    _notes.text = vitals.notes;
    _hr.text = vitals.heartRate?.toString() ?? '';
    _spo2.text = vitals.spo2?.toString() ?? '';
    final referral = app.referrals.where((row) => row.visitId == visit.id && row.status != 'Completed');
    _refer = referral.isNotEmpty;
    _reason.text = referral.isEmpty ? '' : referral.first.reason;
    _hospital = referral.isEmpty ? siteById(visit.site).hospital : referral.first.hospitalName;
    if (app.labsFor(visit.id).any((lab) => !lab.acknowledged)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.read<AppController>().acknowledge(visit.id);
      });
    }
  }

  @override
  void dispose() {
    _treatment.dispose();
    _notes.dispose();
    _reason.dispose();
    _hr.dispose();
    _spo2.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final visit = app.visitById(widget.visitId);
    if (visit == null) return const SizedBox.shrink();
    final patient = app.patientById(visit.patientId);
    final triage = app.triageFor(visit);
    final suggestions = suggestClinicalCare(CdsInput(
      temperatureC: visit.temperature,
      systolic: triage.systolic,
      diastolic: triage.diastolic,
      ageYears: patient?.age,
      gender: patient?.gender,
      weightKg: visit.weight,
      heightCm: visit.height,
      muacCm: visit.muac,
      symptoms: _symptoms,
      dangerSigns: _danger,
      labs: [
        for (final lab in app.labsFor(visit.id)) CdsLab(testType: lab.testType, result: lab.result),
      ],
    ));
    final previous = app.visitsForPatient(visit.patientId).where((row) => row.id != visit.id && (row.diagnosis ?? '').isNotEmpty).take(3);
    final febrile = (visit.temperature ?? 0) >= 38;
    final body = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Patient: ${patient?.fullNameEn.isNotEmpty == true ? patient!.fullNameEn : patient?.fullName ?? ''} / المريض: ${patient?.fullName.isNotEmpty == true ? patient!.fullName : patient?.fullNameEn ?? ''}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            VitalTile(
              label: app.tr('Temp / الحرارة', 'الحرارة'),
              value: visit.temperature == null ? '—' : '${visit.temperature!.toStringAsFixed(1)}°C',
              color: febrile ? HopeColors.red : HopeColors.blue,
              tint: febrile ? const Color(0xFFFFEBEE) : const Color(0xFFE3F2FD),
            ),
            const SizedBox(width: 6),
            VitalTile(
              label: app.tr('HR / النبض', 'النبض'),
              value: '',
              color: HopeColors.blue,
              tint: const Color(0xFFE3F2FD),
              child: TextField(
                controller: _hr,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(isDense: true, hintText: 'bpm', border: InputBorder.none, contentPadding: EdgeInsets.zero),
              ),
            ),
            const SizedBox(width: 6),
            VitalTile(
              label: app.tr('SpO2 / الأكسجين', 'الأكسجين'),
              value: '',
              color: HopeColors.greenDark,
              tint: const Color(0xFFE8F5E9),
              child: TextField(
                controller: _spo2,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(isDense: true, hintText: '%', border: InputBorder.none, contentPadding: EdgeInsets.zero),
              ),
            ),
            const SizedBox(width: 6),
            VitalTile(
              label: app.tr('Weight / الوزن', 'الوزن'),
              value: visit.weight == null ? '—' : '${visit.weight} kg',
              color: HopeColors.blue,
              tint: const Color(0xFFE3F2FD),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'BP ${visit.bloodPressure ?? '—'} · MUAC ${visit.muac ?? '—'} · ${app.tr('Height', 'الطول')} ${visit.height ?? '—'}',
          style: const TextStyle(color: HopeColors.muted),
        ),
        Align(alignment: AlignmentDirectional.centerEnd, child: TriageBadge(result: triage, arabic: app.arabic)),
        if (previous.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            app.tr('Previous: ${previous.map((v) => v.diagnosis).join(', ')}', 'السابق: ${previous.map((v) => diagnosisLabel(v.icd10Code, v.diagnosis, true)).join('، ')}'),
            style: const TextStyle(color: HopeColors.muted),
          ),
        ],
        SectionTitle(app.tr('Danger signs', 'علامات الخطورة')),
        Wrap(
          spacing: 6,
          children: [
            for (final sign in kDangerSigns)
              FilterChip(
                label: Text(app.arabic ? sign.ar : sign.en),
                selected: _danger.contains(sign.id),
                onSelected: (on) => setState(() => on ? _danger.add(sign.id) : _danger.remove(sign.id)),
              ),
          ],
        ),
        SectionTitle(app.tr('Symptoms', 'الأعراض')),
        Wrap(
          spacing: 6,
          children: [
            for (final symptom in kSymptoms)
              FilterChip(
                label: Text(app.arabic ? symptom.ar : symptom.en),
                selected: _symptoms.contains(symptom.id),
                onSelected: (on) => setState(() => on ? _symptoms.add(symptom.id) : _symptoms.remove(symptom.id)),
              ),
          ],
        ),
        SectionTitle(app.tr('Diagnosis / التشخيص', 'التشخيص')),
        for (final item in kDiagnoses) _diagnosisRow(item),
        SectionTitle(app.tr('Clinical suggestions', 'اقتراحات سريرية')),
        Text(app.arabic ? kCdsDisclaimerAr : kCdsDisclaimerEn, style: const TextStyle(color: HopeColors.muted, fontSize: 12)),
        const SizedBox(height: 6),
        if (suggestions.isEmpty) Text(app.tr('No rule matched these findings.', 'لا توجد قاعدة مطابقة لهذه المعطيات.')),
        for (final suggestion in suggestions)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${suggestion.icd10} · ${app.arabic ? suggestion.titleAr : suggestion.titleEn}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(app.arabic ? suggestion.reasonsAr.join(' ') : suggestion.reasonsEn.join(' ')),
                  const SizedBox(height: 6),
                  Text(app.arabic ? suggestion.actionsAr.join('\n') : suggestion.actionsEn.join('\n')),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: () => _apply(app, suggestion, visit),
                      child: Text(app.tr('Use this', 'اعتماد')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        SectionTitle(app.tr('Treatment', 'العلاج')),
        TextField(controller: _treatment, maxLines: 4, decoration: InputDecoration(hintText: app.tr('Treatment and advice', 'العلاج والنصيحة'))),
        const SizedBox(height: 8),
        TextField(controller: _notes, maxLines: 2, decoration: InputDecoration(hintText: app.tr('Notes', 'ملاحظات'))),
        SectionTitle(app.tr('Prescription / الوصفة الطبية', 'الوصفة الطبية')),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: HopeColors.line),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_lines.isEmpty) Text(app.tr('No medicines yet.', 'لا توجد أدوية بعد.')),
              for (var i = 0; i < _lines.length; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(drugLabel(_lines[i].drugName, app.arabic)),
                  subtitle: Text('${_lines[i].dose} · ${_lines[i].quantity}'),
                  trailing: _lines[i].dispensed
                      ? Text(app.tr('Dispensed', 'صُرف'))
                      : IconButton(onPressed: () => setState(() => _lines.removeAt(i)), icon: const Icon(Icons.close)),
                ),
              _AddMedicine(
                site: visit.site,
                onAdd: (line) => setState(() => _lines.add(line)),
              ),
            ],
          ),
        ),
        SectionTitle(app.tr('Laboratory', 'المختبر')),
        Wrap(
          spacing: 6,
          children: [
            for (final test in kLabTests)
              FilterChip(
                label: Text(app.arabic ? test.ar : test.en),
                selected: _labs.contains(test.id),
                onSelected: (on) => setState(() => on ? _labs.add(test.id) : _labs.remove(test.id)),
              ),
          ],
        ),
        if (app.can('referrals')) ...[
        SectionTitle(app.tr('Referral', 'الإحالة')),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(app.tr('Refer this patient', 'تحويل هذه الحالة')),
          value: _refer,
          onChanged: (value) => setState(() => _refer = value),
        ),
        if (_refer) ...[
          DropdownButtonFormField<String>(
            initialValue: _hospital.isEmpty ? null : _hospital,
            decoration: InputDecoration(labelText: app.tr('Hospital', 'المستشفى')),
            items: [
              if (_hospital.isNotEmpty && !app.hospitalChoices.contains(_hospital))
                DropdownMenuItem(value: _hospital, child: Text(_hospital)),
              for (final name in app.hospitalChoices)
                DropdownMenuItem(value: name, child: Text(name)),
            ],
            onChanged: (value) => setState(() => _hospital = value ?? ''),
          ),
          const SizedBox(height: 8),
          TextField(controller: _reason, decoration: InputDecoration(labelText: app.tr('Reason', 'السبب'))),
        ],
        ],
        const SizedBox(height: 8),
        Text(
          app.tr('Lab orders and the referral below are sent with this visit.', 'طلبات المختبر والإحالة أدناه تُرسل مع هذه الزيارة.'),
          style: const TextStyle(color: HopeColors.muted),
        ),
        const SizedBox(height: 12),
        HopePillButton(
          label: app.tr('Send to Pharmacy / إرسال إلى الصيدلية', 'إرسال إلى الصيدلية'),
          color: Theme.of(context).colorScheme.secondary,
          icon: Icons.arrow_forward,
          onPressed: () => _save(app, visit),
        ),
      ],
    );
    if (!widget.showHeader) return HopeRefresh(child: body);
    return Column(
      children: [
        HopeModuleHeader(
          titleEn: 'Doctor',
          titleAr: 'الطبيب',
          onBack: () => app.openVisit(null),
        ),
        Expanded(child: HopeRefresh(child: body)),
      ],
    );
  }

  Widget _diagnosisRow(DiagnosisOption item) {
    final selected = _icd == item.icd10;
    final color = Theme.of(context).colorScheme.primary;
    final icon = switch (item.icd10) {
      'B50.9' => Icons.bug_report_outlined,
      'A09' => Icons.water_drop_outlined,
      'J18.9' => Icons.air,
      'E43' || 'E44.0' => Icons.monitor_weight_outlined,
      _ => Icons.medical_information_outlined,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _icd = item.icd10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.16) : hopeSurface(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? color : hopeLine(context)),
          ),
          child: Row(
            children: [
              Icon(icon, color: selected ? color : HopeColors.muted),
              const SizedBox(width: 10),
              Expanded(child: Text('${item.en} / ${item.ar}', style: const TextStyle(fontWeight: FontWeight.w700))),
              if (selected) const Icon(Icons.check_circle, color: HopeColors.green),
            ],
          ),
        ),
      ),
    );
  }

  void _apply(AppController app, CdsSuggestion suggestion, VisitRec visit) {
    setState(() {
      _icd = suggestion.icd10;
      _treatment.text = app.arabic ? suggestion.actionsAr.join('\n') : suggestion.actionsEn.join('\n');
      if (suggestion.referral) {
        _refer = true;
        _hospital = suggestion.id == 'sam' || suggestion.id == 'mam'
            ? 'OTP / Stabilisation Centre'
            : siteById(visit.site).hospital;
        if (_reason.text.trim().isEmpty) {
          _reason.text = app.arabic ? suggestion.titleAr : suggestion.titleEn;
        }
      }
      if (suggestion.id == 'malaria' && visit.weight != null) {
        final perDose = visit.weight! < 5
            ? 0
            : visit.weight! < 15
                ? 1
                : visit.weight! < 25
                    ? 2
                    : visit.weight! < 35
                        ? 3
                        : 4;
        if (perDose > 0) {
          _lines.removeWhere((line) => line.drugId == stockId(visit.site, 'AL') && !line.dispensed);
          _lines.add(RxLine(
            drugId: stockId(visit.site, 'AL'),
            drugName: 'Artemether-Lumefantrine 20/120',
            quantity: perDose * 6,
            dose: '$perDose tablet(s) per dose, twice daily for 3 days',
            dispensed: false,
          ));
        }
      }
      if (suggestion.id == 'diarrhea') {
        _lines.add(RxLine(drugId: stockId(visit.site, 'ORS'), drugName: 'ORS sachet', quantity: 3, dose: 'After each loose stool', dispensed: false));
        _lines.add(RxLine(drugId: stockId(visit.site, 'ZINC'), drugName: 'Zinc 20mg', quantity: 10, dose: 'Once daily for 10 days', dispensed: false));
      }
    });
  }

  Future<void> _save(AppController app, VisitRec visit) async {
    final diagnosis = diagnosisByIcd(_icd);
    final ok = await app.saveConsultation({
      'visitId': visit.id,
      'icd10': _icd,
      'diagnosis': diagnosis?.en,
      'treatment': _treatment.text,
      'notes': composeVisitNotes(_notes.text, heartRate: int.tryParse(_hr.text.trim()), spo2: int.tryParse(_spo2.text.trim())),
      'symptoms': _symptoms,
      'danger': _danger,
      'lines': _lines,
      'labs': _labs,
      'refer': _refer,
      'hospital': _hospital,
      'reason': _reason.text,
    });
    if (ok && mounted) app.openVisit(null);
  }
}

class _AddMedicine extends StatefulWidget {
  const _AddMedicine({required this.site, required this.onAdd});
  final String site;
  final void Function(RxLine line) onAdd;

  @override
  State<_AddMedicine> createState() => _AddMedicineState();
}

class _AddMedicineState extends State<_AddMedicine> {
  String _key = kDrugs.first.key;
  final _qty = TextEditingController(text: '10');
  final _dose = TextEditingController();

  @override
  void dispose() {
    _qty.dispose();
    _dose.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButton<String>(
          value: _key,
          items: [
            for (final drug in kDrugs)
              DropdownMenuItem(value: drug.key, child: Text(app.arabic ? drug.ar : drug.en)),
          ],
          onChanged: (value) => setState(() => _key = value ?? _key),
        ),
        SizedBox(
          width: 80,
          child: TextField(controller: _qty, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: app.tr('Qty', 'كمية'))),
        ),
        SizedBox(
          width: 180,
          child: TextField(controller: _dose, decoration: InputDecoration(labelText: app.tr('Dose', 'الجرعة'))),
        ),
        TextButton(
          onPressed: () {
            final drug = drugByKey(_key)!;
            final qty = int.tryParse(_qty.text) ?? 0;
            if (qty <= 0) return;
            widget.onAdd(RxLine(
              drugId: stockId(widget.site, drug.key),
              drugName: drug.en,
              quantity: qty,
              dose: _dose.text.trim(),
              dispensed: false,
            ));
          },
          child: Text(app.tr('Add', 'إضافة')),
        ),
      ],
    );
  }
}

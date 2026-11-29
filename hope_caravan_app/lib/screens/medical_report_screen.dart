import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../models/medical.dart';
import '../reports/donor_analytics.dart';
import '../state/app_controller.dart';
import '../widgets/hope_chrome.dart';

class MedicalReportScreen extends StatefulWidget {
  const MedicalReportScreen({super.key});

  @override
  State<MedicalReportScreen> createState() => _MedicalReportScreenState();
}

class _MedicalReportScreenState extends State<MedicalReportScreen> {
  final _title = TextEditingController(text: 'Medical situation report');
  final _clinical = TextEditingController();
  final _epidemic = TextEditingController();
  final _drugs = TextEditingController();
  final _lab = TextEditingController();
  final _referrals = TextEditingController();
  final _recommendations = TextEditingController();
  String? _editingId;

  @override
  void dispose() {
    _title.dispose();
    _clinical.dispose();
    _epidemic.dispose();
    _drugs.dispose();
    _lab.dispose();
    _referrals.dispose();
    _recommendations.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return ModuleFrame(
      titleEn: 'Medical report',
      titleAr: 'التقرير الطبي',
      child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Text(app.tr('Medical situation report', 'تقرير الوضع الطبي'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        TextField(controller: _title, decoration: InputDecoration(labelText: app.tr('Title', 'العنوان'))),
        const SizedBox(height: 8),
        TextField(controller: _clinical, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: app.tr('Clinical load', 'العبء السريري'))),
        const SizedBox(height: 8),
        TextField(controller: _epidemic, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: app.tr('Epidemic warnings', 'تحذيرات الوباء'))),
        const SizedBox(height: 8),
        TextField(controller: _drugs, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: app.tr('Drug shortages', 'نواقص الأدوية'))),
        const SizedBox(height: 8),
        TextField(controller: _lab, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: app.tr('Lab turnaround', 'زمن المختبر'))),
        const SizedBox(height: 8),
        TextField(controller: _referrals, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: app.tr('Referral bottlenecks', 'اختناقات الإحالة'))),
        const SizedBox(height: 8),
        TextField(controller: _recommendations, minLines: 2, maxLines: 5, decoration: InputDecoration(labelText: app.tr('Recommendations', 'التوصيات'))),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(onPressed: () => _prefill(app), child: Text(app.tr('Fill from current data', 'املأ من البيانات الحالية'))),
            FilledButton(onPressed: () => _save(app), child: Text(app.tr('Save report', 'حفظ التقرير'))),
            FilledButton(onPressed: () => _export(context, app), child: Text(app.tr('Export PDF', 'تصدير PDF'))),
          ],
        ),
        const SizedBox(height: 16),
        Text(app.tr('Saved reports', 'التقارير المحفوظة'), style: const TextStyle(fontWeight: FontWeight.w800)),
        for (final report in app.medicalReports)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(report.title),
            subtitle: Text('${report.site} · ${report.periodStart ?? ''}'),
            onTap: () => _load(report),
          ),
      ],
    ),
    );
  }

  void _prefill(AppController app) {
    final analytics = buildDonorAnalytics(
      patients: app.patients,
      visits: app.visits,
      nutrition: app.nutrition,
      dispenses: app.dispenses,
      stock: app.stock,
      referrals: app.referrals,
      financialRecords: app.financialRecords,
      users: app.snapshot?.users ?? const [],
      allocatedBudget: app.settings.totalAllocatedBudget,
      currency: app.settings.currency,
      lowStockThreshold: app.settings.lowStockThreshold,
      expiryWarningDays: app.settings.expiryWarningDays,
      today: DateTime.now(),
      site: app.workingSite,
      range: DonorRange.week,
    );
    final pendingLabs = app.pendingLabs.length;
    setState(() {
      _clinical.text = 'Patients seen: ${analytics.patients}. Red triage: ${analytics.triage['red'] ?? 0}.';
      _epidemic.text = app.outbreakAlerts().map((alert) => alert.messageEn).join('\n');
      _drugs.text = analytics.lowStock.map((item) => '${item.drugName} at ${item.site} (${item.available})').join('\n');
      _lab.text = 'Pending laboratory requests on the open queues: $pendingLabs.';
      _referrals.text =
          'Referrals: ${analytics.referrals}. Pending ${analytics.referralsByStatus['Pending'] ?? 0}, escalated ${analytics.referralsByStatus['Escalated'] ?? 0}.';
    });
  }

  Future<void> _save(AppController app) async {
    final end = app.today;
    final saved = await app.saveMedicalReport(MedicalReport(
      id: _editingId ?? '',
      title: _title.text,
      site: app.workingSite,
      periodStart: end,
      periodEnd: end,
      clinicalLoad: _clinical.text,
      epidemicWarnings: _epidemic.text,
      drugShortages: _drugs.text,
      labTurnaround: _lab.text,
      referralBottlenecks: _referrals.text,
      recommendations: _recommendations.text,
      authorId: app.user?.id,
      createdAt: null,
      updatedAt: null,
    ));
    if (saved) {
      final match = app.medicalReports.where((row) => row.title == _title.text.trim());
      if (match.isNotEmpty) _editingId = match.last.id;
    }
  }

  void _load(MedicalReport report) {
    setState(() {
      _editingId = report.id;
      _title.text = report.title;
      _clinical.text = report.clinicalLoad ?? '';
      _epidemic.text = report.epidemicWarnings ?? '';
      _drugs.text = report.drugShortages ?? '';
      _lab.text = report.labTurnaround ?? '';
      _referrals.text = report.referralBottlenecks ?? '';
      _recommendations.text = report.recommendations ?? '';
    });
  }

  Future<void> _export(BuildContext context, AppController app) async {
    final logo = app.reportLogoBytes;
    final doc = pw.Document();
    final blue = PdfColor.fromHex(app.brandingOrganization.primaryColor);
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          if (logo != null) pw.Image(pw.MemoryImage(logo), width: 120),
          pw.Text(_title.text, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: blue)),
          pw.Text('${app.brandingOrganization.name(false)} · ${app.workingSite}'),
          pw.SizedBox(height: 12),
          _block('Clinical load', _clinical.text),
          _block('Epidemic warnings', _epidemic.text),
          _block('Drug shortages', _drugs.text),
          _block('Lab turnaround', _lab.text),
          _block('Referral bottlenecks', _referrals.text),
          _block('Recommendations', _recommendations.text),
          if (app.brandingOrganization.showHopeCobrand)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 16),
              child: pw.Text('Powered by HOPE Caravan / IDH', style: const pw.TextStyle(fontSize: 9)),
            ),
        ],
      ),
    );
    final bytes = await doc.save();
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'HOPE_medical_report.pdf');
  }

  pw.Widget _block(String title, String body) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 10),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(title, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.Text(body.isEmpty ? '—' : body),
        ],
      ),
    );
  }
}

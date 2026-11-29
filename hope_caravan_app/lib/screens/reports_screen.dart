import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../services/pdf_report.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_widgets.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  int _days = 1;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final report = app.reportData(days: _days);
    final diagnosisBars = report.diagnoses.entries.map((e) => (e.key, e.value)).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final drugBars = report.drugs.entries.map((e) => (e.key, e.value)).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionTitle(app.tr('Donor report', 'تقرير الممول')),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(label: Text(app.tr('Today', 'اليوم')), selected: _days == 1, onSelected: (_) => setState(() => _days = 1)),
            ChoiceChip(label: Text(app.tr('7 days', '7 أيام')), selected: _days == 7, onSelected: (_) => setState(() => _days = 7)),
            ChoiceChip(label: Text(app.tr('30 days', '30 يوماً')), selected: _days == 30, onSelected: (_) => setState(() => _days = 30)),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _stat(app.tr('Patients', 'مرضى'), '${report.patients}', HopeColors.blue),
            _stat(app.tr('Children under 5', 'أطفال دون 5'), '${report.childrenUnderFive}', HopeColors.green),
            _stat(app.tr('Drugs', 'أدوية'), '${report.drugsDispensed}', HopeColors.blueDark),
            _stat(app.tr('Referrals', 'إحالات'), '${report.referrals}', HopeColors.red),
            _stat('SAM', '${report.sam}', HopeColors.red),
            _stat('MAM', '${report.mam}', HopeColors.yellow),
          ],
        ),
        const SizedBox(height: 12),
        Text(app.tr('Top diagnoses', 'أكثر التشخيصات'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        HopeBars(rows: diagnosisBars.take(8).toList()),
        const SizedBox(height: 12),
        Text(app.tr('Medicines dispensed', 'الأدوية المصروفة'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        HopeBars(rows: drugBars.take(8).toList(), color: HopeColors.green),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () async {
              final logo = app.logoBytes;
              if (logo == null) {
                showHopeMessage(context, app.tr('Logo is missing.', 'الشعار غير موجود.'));
                return;
              }
              final bytes = await buildDonorPdf(logoBytes: logo, data: report);
              await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'HOPE_donor_report.pdf');
            },
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(app.tr('Download English PDF for the donor', 'تحميل PDF بالإنجليزي للممول')),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          app.tr(
            'The PDF is in English and carries the HOPE Medical Caravan logo.',
            'ملف PDF بالإنجليزية ويحمل شعار قافلة الأمل الطبية.',
          ),
          style: const TextStyle(color: HopeColors.muted),
        ),
      ],
    );
  }

  Widget _stat(String label, String value, Color color) {
    return SizedBox(width: 150, child: KpiCard(label: label, value: value, icon: Icons.insights_outlined, color: color));
  }
}

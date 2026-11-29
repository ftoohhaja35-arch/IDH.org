import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../models/settings.dart';
import '../reports/donor_analytics.dart';
import '../services/pdf_report.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_widgets.dart';

class DonorInsightPanel extends StatefulWidget {
  const DonorInsightPanel({super.key});

  @override
  State<DonorInsightPanel> createState() => _DonorInsightPanelState();
}

class _DonorInsightPanelState extends State<DonorInsightPanel> {
  String _site = 'All';
  String _org = 'All';
  DonorRange _range = DonorRange.today;
  bool _detailed = true;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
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
      site: _site,
      organizationId: _org,
      range: _range,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(app.tr('Donor insight', 'عرض الممول'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _choice(app.tr('All sites', 'كل المواقع'), _site == 'All', () => setState(() => _site = 'All')),
            for (final site in app.operationalSites)
              _choice(site.label(app.arabic), _site == site.id, () => setState(() => _site = site.id)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _choice(app.tr('All partners', 'كل الشركاء'), _org == 'All', () => setState(() => _org = 'All')),
            for (final org in app.organizations)
              _choice(org.name(app.arabic), _org == org.id, () => setState(() => _org = org.id)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            _choice(app.tr('Today', 'اليوم'), _range == DonorRange.today, () => setState(() => _range = DonorRange.today)),
            _choice(app.tr('7 days', '7 أيام'), _range == DonorRange.week, () => setState(() => _range = DonorRange.week)),
            _choice(app.tr('30 days', '30 يوماً'), _range == DonorRange.month, () => setState(() => _range = DonorRange.month)),
            _choice(app.tr('All', 'الكل'), _range == DonorRange.all, () => setState(() => _range = DonorRange.all)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: Text(app.tr('Summary PDF', 'PDF مختصر')),
              selected: !_detailed,
              onSelected: (_) => setState(() => _detailed = false),
            ),
            ChoiceChip(
              label: Text(app.tr('Detailed PDF', 'PDF تفصيلي')),
              selected: _detailed,
              onSelected: (_) => setState(() => _detailed = true),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _kpi(app.tr('Patients', 'مرضى'), '${analytics.patients}', HopeColors.blue),
            _kpi(app.tr('Children under 5', 'أطفال دون 5'), '${analytics.childrenUnderFive}', HopeColors.green),
            _kpi(app.tr('Drugs', 'أدوية'), '${analytics.drugsDispensed}', HopeColors.blueDark),
            _kpi(app.tr('Referrals', 'إحالات'), '${analytics.referrals}', HopeColors.red),
          ],
        ),
        _section(
          app.tr('Clinical & morbidity', 'العيادة والأمراض'),
          [
            Text(app.tr('Top diagnoses', 'أكثر التشخيصات'), style: const TextStyle(fontWeight: FontWeight.w700)),
            HopeBars(rows: _top(analytics.diagnoses)),
            const SizedBox(height: 8),
            Text(app.tr('Age', 'العمر'), style: const TextStyle(fontWeight: FontWeight.w700)),
            HopeBars(rows: _pairs(analytics.ageBands)),
            const SizedBox(height: 8),
            Text(app.tr('Gender', 'النوع'), style: const TextStyle(fontWeight: FontWeight.w700)),
            HopeBars(rows: _pairs(analytics.gender)),
            const SizedBox(height: 8),
            Text(app.tr('Triage', 'الفرز'), style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('Red ${analytics.triage['red'] ?? 0} · Yellow ${analytics.triage['yellow'] ?? 0} · Green ${analytics.triage['green'] ?? 0}'),
            const SizedBox(height: 8),
            Text(app.tr('Site comparison', 'مقارنة المواقع'), style: const TextStyle(fontWeight: FontWeight.w700)),
            for (final row in analytics.sites)
              Text('${row.site}: ${row.patients} ${app.tr('patients', 'مرضى')} · ${app.tr('red', 'أحمر')} ${row.red} · SAM ${row.sam} · ${app.tr('referrals', 'إحالات')} ${row.referrals}'),
          ],
        ),
        _section(
          app.tr('Nutrition & maternal/child impact', 'التغذية وأثر الأم والطفل'),
          [
            Text('MAM ${analytics.mam} · SAM ${analytics.sam}'),
            Text(app.tr('RUTF / OTP enrollment: ${analytics.rutfEnrollment}', 'تسجيل RUTF / OTP: ${analytics.rutfEnrollment}')),
            Text(app.tr('High-risk cases: ${analytics.highRisk}', 'حالات عالية الخطورة: ${analytics.highRisk}')),
          ],
        ),
        _section(
          app.tr('Pharmacy & supply chain', 'الصيدلية وسلسلة الإمداد'),
          [
            HopeBars(rows: _top(analytics.drugs), color: HopeColors.green),
            Text(app.tr('Low stock', 'مخزون منخفض'), style: const TextStyle(fontWeight: FontWeight.w700)),
            if (analytics.lowStock.isEmpty) Text(app.tr('None', 'لا يوجد')),
            for (final item in analytics.lowStock.take(8))
              Text('${item.drugName} · ${item.site} · ${item.available}'),
            Text(app.tr('Near expiry', 'قرب انتهاء الصلاحية'), style: const TextStyle(fontWeight: FontWeight.w700)),
            if (analytics.nearExpiry.isEmpty) Text(app.tr('None', 'لا يوجد')),
            for (final item in analytics.nearExpiry.take(8))
              Text('${item.drugName} · ${item.expiry ?? ''} · ${item.expired ? app.tr('expired', 'منتهٍ') : app.tr('soon', 'قريب')}'),
          ],
        ),
        _section(
          app.tr('Referrals & outcomes', 'الإحالات والنتائج'),
          [
            Text(app.tr('By status', 'حسب الحالة')),
            HopeBars(rows: _pairs(analytics.referralsByStatus)),
            Text(app.tr('By urgency', 'حسب الخطورة')),
            HopeBars(rows: _pairs(analytics.referralsByUrgency), color: HopeColors.red),
          ],
        ),
        if (analytics.finance.hasData)
          _section(
            app.tr('Financial transparency', 'الشفافية المالية'),
            [
              Text('${app.tr('Allocated', 'المخصص')} ${analytics.finance.currency} ${analytics.finance.allocated.toStringAsFixed(0)}'),
              Text('${app.tr('Spent', 'المصروف')} ${analytics.finance.spent.toStringAsFixed(0)} · ${app.tr('Burn', 'الصرف')} ${analytics.finance.burnRatePercent.toStringAsFixed(1)}%'),
              Text('${app.tr('Remaining', 'المتبقي')} ${analytics.finance.remaining.toStringAsFixed(0)}'),
              if (analytics.costPerPatient != null)
                Text('${app.tr('Cost per patient', 'التكلفة لكل مريض')} ${analytics.finance.currency} ${analytics.costPerPatient!.toStringAsFixed(2)}'),
              Text(app.tr('Spending by category', 'الإنفاق حسب التصنيف'), style: const TextStyle(fontWeight: FontWeight.w700)),
              HopeBars(
                rows: analytics.finance.expenseByCategory.entries
                    .map((entry) => (financeCategoryLabel(entry.key, app.arabic), entry.value.round()))
                    .toList(),
                color: HopeColors.green,
              ),
              Text(app.tr('Spending by site', 'الإنفاق حسب الموقع'), style: const TextStyle(fontWeight: FontWeight.w700)),
              for (final entry in analytics.spendBySite.entries)
                Text('${entry.key}: ${analytics.finance.currency} ${entry.value.toStringAsFixed(0)}'),
            ],
          ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => _export(context, app, analytics),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(app.tr('Download English PDF for the donor', 'تحميل PDF بالإنجليزي للممول')),
          ),
        ),
      ],
    );
  }

  Widget _choice(String label, bool selected, VoidCallback onTap) {
    return ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => onTap());
  }

  Widget _kpi(String label, String value, Color color) {
    return SizedBox(width: 150, child: KpiCard(label: label, value: value, icon: Icons.insights_outlined, color: color));
  }

  Widget _section(String title, List<Widget> children) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
        ),
      ],
    );
  }

  List<(String, int)> _top(Map<String, int> rows) {
    final list = rows.entries.map((entry) => (entry.key, entry.value)).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return list.take(8).toList();
  }

  List<(String, int)> _pairs(Map<String, int> rows) {
    return rows.entries.map((entry) => (entry.key, entry.value)).toList();
  }

  Future<void> _export(BuildContext context, AppController app, DonorAnalytics analytics) async {
    final logo = app.reportLogoBytes;
    if (logo == null) {
      showHopeMessage(context, app.tr('Logo is missing.', 'الشعار غير موجود.'));
      return;
    }
    final org = app.brandingOrganization;
    final end = DateTime.now();
    final start = switch (_range) {
      DonorRange.today => end,
      DonorRange.week => end.subtract(const Duration(days: 6)),
      DonorRange.month => end.subtract(const Duration(days: 29)),
      DonorRange.all => DateTime(end.year, 1, 1),
    };
    final bytes = await buildDonorPdf(
      logoBytes: logo,
      data: DonorReportData(
        site: _site == 'All' ? 'All Darfur sites' : _site,
        from: start,
        to: end,
        patients: analytics.patients,
        childrenUnderFive: analytics.childrenUnderFive,
        drugsDispensed: analytics.drugsDispensed,
        referrals: analytics.referrals,
        sam: analytics.sam,
        mam: analytics.mam,
        diagnoses: analytics.diagnoses,
        drugs: analytics.drugs,
        generatedAt: end,
        orgName: org.name(false),
        primaryHex: org.primaryColor,
        subtitle: org.subtitle(false) ?? 'Donor report — English',
        showHopeCobrand: org.showHopeCobrand,
        sitesCovered: app.operationalSites.map((site) => site.en).join(', '),
        financial: analytics.finance.hasData ? analytics.finance : null,
      ),
      detail: _detailed ? analytics : null,
    );
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'HOPE_donor_report.pdf');
  }
}

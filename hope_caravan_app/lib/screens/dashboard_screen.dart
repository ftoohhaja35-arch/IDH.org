import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../algorithms/pharmacy_forecast.dart';
import '../clinical/catalog.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_widgets.dart';
import 'sync_settings_dialog.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final outbreaks = app.outbreakAlerts();
    final stock = app.stockAlerts;
    final critical = app.criticalToday;
    final diagnoses = <String, int>{};
    for (final visit in app.scopedVisits.where((v) => v.visitDate == app.today)) {
      final label = diagnosisLabel(visit.icd10Code, visit.diagnosis, app.arabic);
      if (label.isEmpty) continue;
      diagnoses[label] = (diagnoses[label] ?? 0) + 1;
    }
    final bars = diagnoses.entries.map((e) => (e.key, e.value)).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if ((app.bannerEn ?? '').isNotEmpty) HopeBanner(text: bannerText(app), onClose: app.clearBanner),
        Text(
          app.tr('Hello, ${app.user?.displayName(false) ?? ''}', 'مرحباً، ${app.user?.displayName(true) ?? ''}'),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        Text(app.today, style: const TextStyle(color: HopeColors.muted)),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 900 ? 4 : 2;
            return GridView.count(
              crossAxisCount: columns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: columns == 4 ? 2.3 : 1.7,
              children: [
                KpiCard(
                  label: app.tr("Today's patients", 'مرضى اليوم'),
                  value: '${app.todayPatients}',
                  icon: Icons.groups_2_outlined,
                  color: HopeColors.blue,
                ),
                KpiCard(
                  label: app.tr('Children under 5', 'أطفال دون الخامسة'),
                  value: '${app.todayChildren}',
                  icon: Icons.child_care_outlined,
                  color: HopeColors.green,
                ),
                KpiCard(
                  label: app.tr('Drugs dispensed', 'أدوية صُرفت'),
                  value: '${app.todayDrugs}',
                  icon: Icons.medication_outlined,
                  color: HopeColors.blueDark,
                ),
                KpiCard(
                  label: app.tr('Referrals', 'حالات إحالة'),
                  value: '${app.todayReferrals}',
                  icon: Icons.local_hospital_outlined,
                  color: HopeColors.red,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        if (app.can('register'))
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: HopeColors.red, minimumSize: const Size.fromHeight(54)),
              onPressed: () => app.openSection('register'),
              icon: const Icon(Icons.add),
              label: Text(app.tr('+ New patient', '+ مريض جديد')),
            ),
          ),
        const SizedBox(height: 14),
        _syncRow(context, app),
        const SizedBox(height: 8),
        SectionTitle(app.tr('Alerts', 'تنبيهات')),
        if (critical.isEmpty && outbreaks.isEmpty && stock.isEmpty)
          Text(app.tr('No active alerts.', 'لا توجد تنبيهات نشطة.')),
        for (final visit in critical)
          _alert(
            color: HopeColors.red,
            title: '${app.patientById(visit.patientId)?.displayName(app.arabic) ?? visit.patientId} · ${app.tr('Emergency', 'طارئ')}',
            body: app.triageFor(visit).reasonsEn.isEmpty
                ? ''
                : (app.arabic ? app.triageFor(visit).reasonsAr.join(' · ') : app.triageFor(visit).reasonsEn.join(' · ')),
            onTap: app.can('clinic') ? () => app.openVisit(visit.id) : null,
          ),
        for (final alert in outbreaks)
          _alert(
            color: alert.severity == 'spike' ? HopeColors.red : HopeColors.yellow,
            title: app.tr('Outbreak signal · ${alert.diagnosisKey}', 'مؤشر وباء · ${alert.diagnosisKey}'),
            body: app.arabic ? alert.messageAr : alert.messageEn,
          ),
        for (final item in stock.take(6))
          _alert(
            color: item.stockout || item.expired ? HopeColors.red : HopeColors.yellow,
            title: app.tr(item.drugName, drugLabel(item.drugName, true)),
            body: _stockText(app, item),
            onTap: app.can('pharmacy') ? () => app.openSection('pharmacy') : null,
          ),
        const SizedBox(height: 8),
        SectionTitle(app.tr("Today's diagnoses", 'تشخيصات اليوم')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: HopeBars(rows: bars.take(6).toList()),
          ),
        ),
      ],
    );
  }

  Widget _syncRow(BuildContext context, AppController app) {
    final pending = app.snapshot?.pendingSync ?? 0;
    return Row(
      children: [
        Icon(
          app.syncState == 'offline' ? Icons.cloud_off_outlined : Icons.cloud_sync_outlined,
          color: pending == 0 ? HopeColors.green : HopeColors.blue,
          size: 18,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            app.tr('$pending change(s) waiting to sync', '$pending تغيير بانتظار المزامنة'),
            style: const TextStyle(color: HopeColors.muted),
          ),
        ),
        TextButton(
          key: const Key('dashboard-sync'),
          onPressed: () => showSyncSettingsDialog(context),
          child: Text(app.tr('Sync', 'مزامنة')),
        ),
      ],
    );
  }

  Widget _alert({required Color color, required String title, required String body, VoidCallback? onTap}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: HopeColors.line),
            ),
            child: Row(
              children: [
                Container(width: 6, height: 64, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                        if (body.isNotEmpty)
                          Text(body, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: HopeColors.muted)),
                      ],
                    ),
                  ),
                ),
                if (onTap != null) const Icon(Icons.chevron_right, color: HopeColors.muted),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _stockText(AppController app, StockForecast item) {
    final days = item.daysRemaining == null ? '—' : item.daysRemaining!.toStringAsFixed(0);
    if (item.stockout) return app.tr('Stock-out', 'المخزون صفر');
    if (item.expired) return app.tr('Expired', 'منتهي الصلاحية');
    if (item.expiryAlert) {
      return app.tr('Expires ${item.expiry?.toIso8601String().substring(0, 10) ?? ''}', 'ينتهي ${item.expiry?.toIso8601String().substring(0, 10) ?? ''}');
    }
    return app.tr('$days days left · ${item.available} left', 'متبقي $days يوم · الكمية ${item.available}');
  }
}

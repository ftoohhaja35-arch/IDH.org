import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../algorithms/pharmacy_forecast.dart';
import '../clinical/catalog.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_widgets.dart';
import 'donor_insight_panel.dart';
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
        Row(
          children: [
            HopeLogo(height: 56, bytes: app.customLogoBytes),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    app.brandName,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.primary),
                  ),
                  Text(
                    app.tr('Hello, ${app.user?.displayName(false) ?? ''}', 'مرحباً، ${app.user?.displayName(true) ?? ''}'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(app.today, style: const TextStyle(color: HopeColors.muted)),
                  if (app.brandingOrganization.showHopeCobrand && app.brandingOrganization.id != 'org-hope')
                    Text(
                      app.tr('Powered by HOPE Caravan / IDH', 'بدعم قافلة الأمل / IDH'),
                      style: const TextStyle(color: HopeColors.muted, fontSize: 12),
                    ),
                ],
              ),
            ),
          ],
        ),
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
                if (app.settings.modulePharmacy)
                  KpiCard(
                    label: app.tr('Drugs dispensed', 'أدوية صُرفت'),
                    value: '${app.todayDrugs}',
                    icon: Icons.medication_outlined,
                    color: HopeColors.blueDark,
                  ),
                if (app.settings.moduleReferrals)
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
        if (app.can('settings') || app.can('finance')) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (app.can('settings'))
                OutlinedButton.icon(
                  key: const Key('dashboard-system-settings'),
                  onPressed: () => app.openSettings(),
                  icon: const Icon(Icons.tune),
                  label: Text(app.tr('System settings', 'إعدادات النظام')),
                ),
              if (app.can('finance'))
                OutlinedButton.icon(
                  key: const Key('dashboard-finance'),
                  onPressed: () => app.openSection('finance'),
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: Text(app.tr('Finance & Budget', 'المالية والميزانية')),
                ),
            ],
          ),
        ],
        if (app.openDirectiveCount > 0)
          Card(
            child: ListTile(
              leading: Badge(
                label: Text('${app.openDirectiveCount}'),
                child: const Icon(Icons.campaign_outlined),
              ),
              title: Text(app.tr('Open medical directives', 'توجيهات طبية مفتوحة')),
              subtitle: Text(app.directivesForCurrentUser().first.title),
              onTap: app.can('directives') ? () => app.openSection('directives') : null,
            ),
          ),
        if (app.user?.role == 'MedicalDirector' || app.user?.role == 'Admin') ...[
          const SizedBox(height: 8),
          Text(app.tr('Clinical oversight', 'الإشراف السريري'), style: const TextStyle(fontWeight: FontWeight.w800)),
          if (app.criticalToday.isEmpty) Text(app.tr('No red-triage cases right now.', 'لا توجد حالات فرز أحمر الآن.')),
          for (final visit in app.criticalToday.take(5))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(app.patientById(visit.patientId)?.displayName(app.arabic) ?? visit.patientId),
              subtitle: Text('${visit.site} · ${visit.triageColor ?? ''}'),
              onTap: app.can('clinic') ? () => app.openVisit(visit.id) : null,
            ),
          for (final referral in app.openReferrals.where((row) => row.status == 'Pending' || row.status == 'Escalated').take(6))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(referral.hospitalName.isEmpty ? app.tr('Referral', 'إحالة') : referral.hospitalName),
              subtitle: Text('${referral.status} · ${referral.reason}'),
              trailing: Wrap(
                spacing: 4,
                children: [
                  TextButton(onPressed: () => app.setReferral(referral.id, 'Arrived'), child: Text(app.tr('Approve', 'اعتماد'))),
                  TextButton(onPressed: () => app.escalateReferral(referral), child: Text(app.tr('Escalate', 'تصعيد'))),
                ],
              ),
            ),
        ],
        if (app.user?.role == 'Viewer' && app.settings.moduleDonorReport) ...[
          const SizedBox(height: 12),
          const DonorInsightPanel(),
        ],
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

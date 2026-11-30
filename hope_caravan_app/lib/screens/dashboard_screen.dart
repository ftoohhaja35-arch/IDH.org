import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../algorithms/pharmacy_forecast.dart';
import '../clinical/catalog.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_chrome.dart';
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
    final bars = diagnoses.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => b.$2.compareTo(a.$2));
    final modules = <(String, IconData, String, String)>[
      ('register', Icons.person_add_alt_1, 'Patients', 'المرضى'),
      ('clinic', Icons.medical_services_outlined, 'Clinic', 'العيادة'),
      ('pharmacy', Icons.medication_outlined, 'Pharmacy', 'الصيدلية'),
      ('lab', Icons.science_outlined, 'Laboratory', 'المختبر'),
      ('nutrition', Icons.monitor_weight_outlined, 'Nutrition', 'التغذية'),
      ('referrals', Icons.local_hospital_outlined, 'Referrals', 'الإحالات'),
      ('directives', Icons.campaign_outlined, 'Directives', 'التوجيهات'),
      ('reports', Icons.insights_outlined, 'Donor insights', 'رؤى الممول'),
      ('finance', Icons.account_balance_wallet_outlined, 'Finance', 'المالية'),
      ('medical-reports', Icons.fact_check_outlined, 'Medical report', 'التقرير الطبي'),
      ('settings', Icons.tune, 'Settings', 'الإعدادات'),
    ];
    return Column(
      children: [
        const HopeDashboardHeader(),
        Expanded(
          child: HopeRefresh(
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: kHopeScreenPadding,
              children: [
                const HopeSectionPill(text: 'Dashboard  |  لوحة التحكم'),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey(app.workingSite),
                  initialValue: app.workingSite,
                  decoration: InputDecoration(
                    labelText: app.tr('Location / الموقع', 'الموقع / Location'),
                    prefixIcon: const Icon(Icons.location_on_outlined),
                  ),
                  items: [
                    if (app.canSwitchSite) DropdownMenuItem(value: 'All', child: Text(app.tr('All sites', 'كل المواقع'))),
                    for (final site in app.operationalSites)
                      DropdownMenuItem(value: site.id, child: Text(site.label(app.arabic))),
                  ],
                  onChanged: app.canSwitchSite
                      ? (value) {
                          if (value != null) app.setSite(value);
                        }
                      : null,
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final site in app.operationalSites) ...[
                        HopeSiteChip(
                          key: Key('site-chip-${site.id}'),
                          label: sitePillLabel(site.id, site.en, site.ar, app.arabic),
                          selected: app.workingSite == site.id,
                          onSelected: app.canSwitchSite ? () => app.setSite(site.id) : null,
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.15,
                  children: [
                    HopeSummaryCard(
                      label: app.tr("Patients today / مرضى اليوم", 'مرضى اليوم'),
                      value: '${app.todayPatients}',
                      icon: Icons.groups_2_outlined,
                      color: HopeColors.blue,
                      tint: const Color(0xFFE3F2FD),
                    ),
                    HopeSummaryCard(
                      label: app.tr('Children / الأطفال', 'الأطفال'),
                      value: '${app.todayChildren}',
                      icon: Icons.child_care_outlined,
                      color: HopeColors.greenDark,
                      tint: const Color(0xFFE8F5E9),
                    ),
                    HopeSummaryCard(
                      label: app.tr('Medicines dispensed / الأدوية المصروفة', 'الأدوية المصروفة'),
                      value: '${app.todayDrugs}',
                      icon: Icons.medication_outlined,
                      color: HopeColors.greenDark,
                      tint: const Color(0xFFE8F5E9),
                    ),
                    HopeSummaryCard(
                      label: app.tr('Referrals / الإحالات', 'الإحالات'),
                      value: '${app.todayReferrals}',
                      icon: Icons.local_hospital_outlined,
                      color: HopeColors.blue,
                      tint: const Color(0xFFE3F2FD),
                    ),
                  ],
                ),
                if (app.can('register')) ...[
                  const SizedBox(height: 14),
                  HopePillButton(
                    label: app.tr('+ New Patient / مريض جديد +', '+ مريض جديد +'),
                    color: HopeColors.red,
                    icon: Icons.add,
                    onPressed: () => app.openSection('register'),
                  ),
                ],
                if (app.can('lab')) ...[
                  const SizedBox(height: 14),
                  _labCard(context, app),
                ],
                const SizedBox(height: 14),
                Text(app.tr('Modules', 'الأقسام'), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in modules)
                      if (app.can(item.$1))
                        ActionChip(
                          avatar: Icon(item.$2, size: 18, color: Theme.of(context).colorScheme.primary),
                          label: Text(app.tr(item.$3, item.$4)),
                          onPressed: () => item.$1 == 'settings' ? app.openSettings() : app.openSection(item.$1),
                        ),
                  ],
                ),
                const SizedBox(height: 8),
                if ((app.bannerEn ?? '').isNotEmpty) HopeBanner(text: bannerText(app), onClose: app.clearBanner),
                _syncRow(context, app),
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
                if (critical.isEmpty && outbreaks.isEmpty && stock.isEmpty) Text(app.tr('No active alerts.', 'لا توجد تنبيهات نشطة.')),
                for (final visit in critical)
                  _alert(
                    context,
                    color: HopeColors.red,
                    title: '${app.patientById(visit.patientId)?.displayName(app.arabic) ?? visit.patientId} · ${app.tr('Emergency', 'طارئ')}',
                    body: app.triageFor(visit).reasonsEn.isEmpty
                        ? ''
                        : (app.arabic ? app.triageFor(visit).reasonsAr.join(' · ') : app.triageFor(visit).reasonsEn.join(' · ')),
                    onTap: app.can('clinic') ? () => app.openVisit(visit.id) : null,
                  ),
                for (final alert in outbreaks)
                  _alert(
                    context,
                    color: alert.severity == 'spike' ? HopeColors.red : HopeColors.yellow,
                    title: app.tr('Outbreak signal · ${alert.diagnosisKey}', 'مؤشر وباء · ${alert.diagnosisKey}'),
                    body: app.arabic ? alert.messageAr : alert.messageEn,
                  ),
                for (final item in stock.take(6))
                  _alert(
                    context,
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
            ),
          ),
        ),
      ],
    );
  }

  Widget _labCard(BuildContext context, AppController app) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(app.tr('Laboratory', 'المختبر'), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              app.tr(
                'Pending ${app.labCount('pending')} · In progress ${app.labCount('in_progress')} · Completed ${app.labCount('completed')}',
                'المعلقة ${app.labCount('pending')} · قيد الفحص ${app.labCount('in_progress')} · المكتملة ${app.labCount('completed')}',
              ),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: () => app.openSection('lab'), child: Text(app.tr('Open lab workbench', 'فتح منصة المختبر'))),
          ],
        ),
      ),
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

  Widget _alert(BuildContext context, {required Color color, required String title, required String body, VoidCallback? onTap}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: hopeSurface(context),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: hopeLine(context)),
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
                        if (body.isNotEmpty) Text(body, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: hopeMuted(context))),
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

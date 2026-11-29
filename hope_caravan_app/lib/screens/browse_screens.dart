import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_chrome.dart';
import 'lab_screen.dart';
import 'sync_settings_dialog.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final items = <(String, IconData, String, String)>[
      if (app.can('register')) ('register', Icons.person_add_alt_1, 'Register', 'تسجيل مريض'),
      if (app.can('clinic')) ('clinic', Icons.medical_services_outlined, 'Clinic', 'العيادة'),
      if (app.can('pharmacy')) ('pharmacy', Icons.medication_outlined, 'Pharmacy', 'الصيدلية'),
      if (app.can('lab')) ('lab', Icons.science_outlined, 'Laboratory', 'المختبر'),
      if (app.can('nutrition')) ('nutrition', Icons.monitor_weight_outlined, 'Nutrition', 'التغذية'),
      if (app.can('referrals')) ('referrals', Icons.local_hospital_outlined, 'Referrals', 'الإحالات'),
      if (app.can('directives')) ('directives', Icons.campaign_outlined, 'Directives', 'التوجيهات'),
      if (app.can('reports')) ('reports', Icons.insights_outlined, 'Donor insights', 'رؤى الممول'),
      if (app.can('finance')) ('finance', Icons.account_balance_wallet_outlined, 'Finance & Budget', 'المالية والميزانية'),
      if (app.can('medical-reports')) ('medical-reports', Icons.fact_check_outlined, 'Medical report', 'التقرير الطبي'),
      if (app.can('settings')) ('settings', Icons.tune, 'System settings', 'إعدادات النظام'),
    ];
    return ModuleFrame(
      titleEn: 'More',
      titleAr: 'المزيد',
      onBack: () => app.openSection('dashboard'),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          for (final item in items)
            ListTile(
              leading: Icon(item.$2, color: Theme.of(context).colorScheme.primary),
              title: Text(app.tr(item.$3, item.$4)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => item.$1 == 'settings' ? app.openSettings() : app.openSection(item.$1),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.cloud_sync_outlined),
            title: Text(app.tr('Sync', 'مزامنة')),
            onTap: () => showSyncSettingsDialog(context),
          ),
          ListTile(
            leading: const Icon(Icons.language),
            title: Text(app.arabic ? 'English' : 'العربية'),
            onTap: app.toggleLanguage,
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(app.tr('About', 'عن النظام')),
            onTap: () => _about(context, app),
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(app.tr('Sign out', 'خروج')),
            onTap: app.logout,
          ),
        ],
      ),
    );
  }

  void _about(BuildContext context, AppController app) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(app.brandName),
        content: Text(
          app.tr(
            '${app.brandingOrganization.name(false)}\nHOPE Caravan System V1.2.1\nEng. Fath Al-Rahman Gamareldin\nIDH Organization / Hajana\nTawila, El Fasher, El Geneina, Zalingei, Nyala\n+249 99 599 0007\nFtoohhaja35@gmail.com',
            '${app.brandingOrganization.name(true)}\nنظام قافلة الأمل الطبية — الإصدار 1.2.1\nم. فتح الرحمن قمرالدين\nمنظمة IDH / هجانة\nطويلة، الفاشر، الجنينة، زالنجي، نيالا\n+249 99 599 0007\nFtoohhaja35@gmail.com',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(app.tr('Close', 'إغلاق'))),
        ],
      ),
    );
  }
}

class PatientDirectoryScreen extends StatefulWidget {
  const PatientDirectoryScreen({super.key});

  @override
  State<PatientDirectoryScreen> createState() => _PatientDirectoryScreenState();
}

class _PatientDirectoryScreenState extends State<PatientDirectoryScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final rows = app.search(_query);
    return ModuleFrame(
      titleEn: 'Patients',
      titleAr: 'المرضى',
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: app.tr('Name, ID or QR', 'الاسم أو الرقم أو QR'),
              prefixIcon: const Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 8),
          if (rows.isEmpty) Text(app.tr('No patients at this site.', 'لا يوجد مرضى في هذا الموقع.')),
          for (final patient in rows.take(40))
            Card(
              child: ListTile(
                title: Text(patient.displayName(app.arabic), style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('${patient.id} · ${patient.ageLabel(app.arabic)} · ${patient.location ?? ''}'),
                trailing: app.canManageLab
                    ? TextButton(
                        onPressed: () => showLabOrderDialog(context),
                        child: Text(app.tr('Lab', 'مختبر')),
                      )
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}

class StockGlanceScreen extends StatelessWidget {
  const StockGlanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final rows = app.stockForecasts();
    return ModuleFrame(
      titleEn: 'Inventory',
      titleAr: 'المخزون',
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text(app.tr('Stock is read only for this role.', 'المخزون للعرض فقط لهذا الدور.')),
          const SizedBox(height: 8),
          for (final item in rows)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(item.drugName, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${item.site} · ${item.available}'),
              trailing: item.needsAttention ? const Icon(Icons.warning_amber_rounded, color: HopeColors.red) : null,
            ),
        ],
      ),
    );
  }
}

class ReferralsScreen extends StatelessWidget {
  const ReferralsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final rows = app.openReferrals;
    final editable = app.can('referrals') && !app.isViewer;
    return ModuleFrame(
      titleEn: 'Referrals',
      titleAr: 'الإحالات',
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (rows.isEmpty) Text(app.tr('No open referrals.', 'لا توجد إحالات مفتوحة.')),
          for (final referral in rows)
            Card(
              child: ListTile(
                title: Text(referral.hospitalName.isEmpty ? app.tr('Referral', 'إحالة') : referral.hospitalName),
                subtitle: Text('${referral.status} · ${referral.reason}'),
                trailing: editable
                    ? DropdownButton<String>(
                        value: referral.status,
                        items: const [
                          DropdownMenuItem(value: 'Pending', child: Text('Pending')),
                          DropdownMenuItem(value: 'Arrived', child: Text('Arrived')),
                          DropdownMenuItem(value: 'Completed', child: Text('Completed')),
                          DropdownMenuItem(value: 'Escalated', child: Text('Escalated')),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          if (value == 'Escalated') {
                            app.escalateReferral(referral);
                          } else {
                            app.setReferral(referral.id, value);
                          }
                        },
                      )
                    : Text(referral.status),
              ),
            ),
        ],
      ),
    );
  }
}

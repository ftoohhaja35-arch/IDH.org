import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../clinical/catalog.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_widgets.dart';
import 'dashboard_screen.dart';
import 'directives_screen.dart';
import 'finance_screen.dart';
import 'medical_report_screen.dart';
import 'sync_settings_dialog.dart';
import 'system_settings_screen.dart';
import 'doctor_screen.dart';
import 'lab_screen.dart';
import 'nutrition_screen.dart';
import 'pharmacy_screen.dart';
import 'register_screen.dart';
import 'reports_screen.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key});

  static const _items = <(String, IconData)>[
    ('dashboard', Icons.space_dashboard_rounded),
    ('register', Icons.person_add_alt_1),
    ('clinic', Icons.medical_services_outlined),
    ('pharmacy', Icons.medication_outlined),
    ('lab', Icons.science_outlined),
    ('nutrition', Icons.monitor_weight_outlined),
    ('reports', Icons.picture_as_pdf_outlined),
    ('finance', Icons.account_balance_wallet_outlined),
    ('directives', Icons.campaign_outlined),
    ('medical-reports', Icons.fact_check_outlined),
    ('settings', Icons.tune),
  ];

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final wide = MediaQuery.sizeOf(context).width >= 1080;
    final body = _body(app);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: Row(
          children: [
            HopeLogo(height: 42, bytes: app.customLogoBytes),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                app.brandName,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: ColoredBox(color: Theme.of(context).colorScheme.primary, child: const SizedBox(height: 3)),
        ),
        actions: [
          if (app.canSwitchSite)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: DropdownButton<String>(
                value: app.workingSite,
                underline: const SizedBox.shrink(),
                items: [
                  DropdownMenuItem(value: 'All', child: Text(app.tr('All sites', 'كل المواقع'))),
                  for (final site in app.operationalSites)
                    DropdownMenuItem(value: site.id, child: Text(site.label(app.arabic))),
                ],
                onChanged: (value) {
                  if (value != null) app.setSite(value);
                },
              ),
            ),
          if (!app.canSwitchSite)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  app.siteLabel(app.workingSite),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          IconButton(
            tooltip: app.arabic ? 'English' : 'العربية',
            onPressed: app.toggleLanguage,
            icon: Text(app.arabic ? 'EN' : 'ع', style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          IconButton(
            key: const Key('open-sync-settings'),
            tooltip: app.tr('Sync', 'مزامنة'),
            onPressed: () => showSyncSettingsDialog(context),
            icon: Badge(
              isLabelVisible: (app.snapshot?.pendingSync ?? 0) > 0,
              label: Text('${app.snapshot?.pendingSync ?? 0}'),
              child: Icon(app.syncState == 'offline' ? Icons.cloud_off_outlined : Icons.cloud_sync_outlined),
            ),
          ),
          if (app.can('settings'))
            IconButton(
              key: const Key('open-system-settings'),
              tooltip: app.tr('System settings', 'إعدادات النظام'),
              onPressed: () => app.openSettings(),
              icon: const Icon(Icons.tune),
            ),
          IconButton(
            tooltip: app.tr('About', 'عن النظام'),
            onPressed: () => _about(context, app),
            icon: const Icon(Icons.info_outline),
          ),
          IconButton(
            tooltip: app.tr('Sign out', 'خروج'),
            onPressed: app.logout,
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 4),
        ],
      ),
      drawer: wide ? null : Drawer(child: _nav(context, app, closeDrawer: true)),
      body: wide
          ? Row(
              children: [
                SizedBox(width: 250, child: Material(color: Colors.white, child: _nav(context, app))),
                Expanded(child: body),
              ],
            )
          : body,
    );
  }

  Widget _body(AppController app) {
    if (app.section != 'dashboard' && !app.can(app.section)) {
      return Center(
        child: Text(app.tr('This role cannot open that screen.', 'هذا الدور لا يفتح هذه الشاشة.')),
      );
    }
    return switch (app.section) {
      'register' => const RegisterScreen(),
      'clinic' => const DoctorScreen(),
      'pharmacy' => const PharmacyScreen(),
      'lab' => const LabScreen(),
      'nutrition' => const NutritionScreen(),
      'reports' => const ReportsScreen(),
      'finance' => const FinanceScreen(),
      'directives' => const DirectivesScreen(),
      'medical-reports' => const MedicalReportScreen(),
      'settings' => const SystemSettingsScreen(),
      _ => const DashboardScreen(),
    };
  }

  Widget _nav(BuildContext context, AppController app, {bool closeDrawer = false}) {
    String label(String id) => switch (id) {
          'dashboard' => app.tr('Dashboard', 'الرئيسية'),
          'register' => app.tr('Register', 'تسجيل مريض'),
          'clinic' => app.tr('Clinic', 'العيادة'),
          'pharmacy' => app.tr('Pharmacy', 'الصيدلية'),
          'lab' => app.tr('Laboratory', 'المختبر'),
          'nutrition' => app.tr('Nutrition', 'التغذية'),
          'reports' => app.tr('Reports', 'التقارير'),
          'finance' => app.tr('Finance & Budget', 'المالية والميزانية'),
          'directives' => app.tr('Directives', 'التوجيهات'),
          'medical-reports' => app.tr('Medical report', 'التقرير الطبي'),
          'settings' => app.tr('System settings', 'إعدادات النظام'),
          _ => id,
        };
    return SafeArea(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            color: HopeColors.blue,
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HopeLogo(height: 64, bytes: app.customLogoBytes),
                const SizedBox(height: 8),
                Text(
                  app.user?.displayName(app.arabic) ?? '',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                ),
                Text(
                  _roleLabel(app),
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final item in _items)
                  if (item.$1 == 'dashboard' || app.can(item.$1))
                    ListTile(
                      leading: Icon(item.$2, color: app.section == item.$1 ? Theme.of(context).colorScheme.primary : HopeColors.muted),
                      title: Text(
                        label(item.$1),
                        style: TextStyle(
                          fontWeight: app.section == item.$1 ? FontWeight.w800 : FontWeight.w600,
                          color: app.section == item.$1 ? Theme.of(context).colorScheme.primary : HopeColors.ink,
                        ),
                      ),
                      trailing: item.$1 == 'directives' && app.openDirectiveCount > 0
                          ? CircleAvatar(
                              radius: 11,
                              backgroundColor: HopeColors.red,
                              child: Text('${app.openDirectiveCount}', style: const TextStyle(color: Colors.white, fontSize: 11)),
                            )
                          : null,
                      selected: app.section == item.$1,
                      onTap: () {
                        if (item.$1 == 'settings') {
                          app.openSettings();
                        } else {
                          app.openSection(item.$1);
                        }
                        if (closeDrawer) Navigator.pop(context);
                      },
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _roleLabel(AppController app) {
    for (final role in kRoles) {
      if (role.id == app.user?.role) return app.arabic ? role.ar : role.en;
    }
    return app.user?.role ?? '';
  }

  void _about(BuildContext context, AppController app) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(app.brandName),
        content: Text(
          app.tr(
            '${app.brandingOrganization.name(false)}\nHOPE Caravan System V1.2\nEng. Fath Al-Rahman Gamareldin\nIDH Organization / Hajana\nTawila, El Fasher, El Geneina, Zalingei, Nyala\n+249 99 599 0007\nFtoohhaja35@gmail.com',
            '${app.brandingOrganization.name(true)}\nنظام قافلة الأمل الطبية — الإصدار 1.2\nم. فتح الرحمن قمرالدين\nمنظمة IDH / هجانة\nطويلة، الفاشر، الجنينة، زالنجي، نيالا\n+249 99 599 0007\nFtoohhaja35@gmail.com',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(app.tr('Close', 'إغلاق'))),
        ],
      ),
    );
  }
}

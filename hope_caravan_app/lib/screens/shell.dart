import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../clinical/catalog.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_widgets.dart';
import '../widgets/hope_chrome.dart';
import 'browse_screens.dart';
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
      body: wide
          ? Row(
              children: [
                SizedBox(width: 250, child: Material(color: Theme.of(context).colorScheme.surface, child: _nav(context, app))),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: app.shellTab,
              onDestinationSelected: app.selectShellTab,
              destinations: [
                NavigationDestination(icon: const Icon(Icons.space_dashboard_rounded), label: app.tr('Dashboard', 'لوحة التحكم')),
                NavigationDestination(icon: const Icon(Icons.people_alt_outlined), label: app.tr('Patients', 'المرضى')),
                NavigationDestination(icon: const Icon(Icons.inventory_2_outlined), label: app.tr('Inventory', 'المخزون')),
                NavigationDestination(icon: const Icon(Icons.more_horiz), label: app.tr('More', 'المزيد')),
              ],
            ),
    );
  }

  Widget _body(AppController app) {
    const alwaysOpen = {'dashboard', 'more', 'patients', 'inventory'};
    if (!alwaysOpen.contains(app.section) && !app.can(app.section)) {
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
      'referrals' => const ReferralsScreen(),
      'patients' => const PatientDirectoryScreen(),
      'inventory' => const StockGlanceScreen(),
      'more' => const MoreScreen(),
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
                          color: app.section == item.$1 ? Theme.of(context).colorScheme.primary : hopeInk(context),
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
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.refresh),
            title: Text(app.tr('Refresh', 'تحديث')),
            onTap: () => runHopeRefresh(context),
          ),
          ListTile(
            key: const Key('open-sync-settings'),
            leading: const Icon(Icons.cloud_sync_outlined),
            title: Text(app.tr('Sync', 'مزامنة')),
            onTap: () => showSyncSettingsDialog(context),
          ),
          ListTile(
            leading: const Icon(Icons.language),
            title: Text(app.arabic ? 'English' : 'العربية'),
            onTap: app.toggleLanguage,
          ),
          if (app.can('settings'))
            ListTile(
              key: const Key('open-system-settings'),
              leading: const Icon(Icons.tune),
              title: Text(app.tr('System settings', 'إعدادات النظام')),
              onTap: () => app.openSettings(),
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

  String _roleLabel(AppController app) {
    for (final role in kRoles) {
      if (role.id == app.user?.role) return app.arabic ? role.ar : role.en;
    }
    return app.user?.role ?? '';
  }

}

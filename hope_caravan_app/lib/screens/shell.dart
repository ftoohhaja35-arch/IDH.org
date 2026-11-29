import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../clinical/catalog.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_widgets.dart';
import 'dashboard_screen.dart';
import 'sync_settings_dialog.dart';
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
            const HopeLogo(height: 42),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                app.tr('HOPE Medical Caravan', 'قافلة الأمل الطبية'),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
              ),
            ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(3),
          child: ColoredBox(color: HopeColors.blue, child: SizedBox(height: 3)),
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
                  for (final site in kSites)
                    DropdownMenuItem(value: site.id, child: Text(app.arabic ? site.ar : site.en)),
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
                  app.arabic ? siteById(app.workingSite).ar : app.workingSite,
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
                const HopeLogo(height: 64),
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
                      leading: Icon(item.$2, color: app.section == item.$1 ? HopeColors.blue : HopeColors.muted),
                      title: Text(
                        label(item.$1),
                        style: TextStyle(
                          fontWeight: app.section == item.$1 ? FontWeight.w800 : FontWeight.w600,
                          color: app.section == item.$1 ? HopeColors.blue : HopeColors.ink,
                        ),
                      ),
                      selected: app.section == item.$1,
                      onTap: () {
                        app.openSection(item.$1);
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
        title: Text(app.tr('HOPE Medical Caravan', 'قافلة الأمل الطبية')),
        content: Text(
          app.tr(
            'HOPE Caravan System V1.1\nEng. Fath Al-Rahman Gamareldin\nIDH Organization / Hajana\nTawila, El Fasher, El Geneina, Zalingei, Nyala\n+249 99 599 0007\nFtoohhaja35@gmail.com',
            'نظام قافلة الأمل الطبية — الإصدار 1.1\nم. فتح الرحمن قمرالدين\nمنظمة IDH / هجانة\nطويلة، الفاشر، الجنينة، زالنجي، نيالا\n+249 99 599 0007\nFtoohhaja35@gmail.com',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(app.tr('Close', 'إغلاق'))),
        ],
      ),
    );
  }
}

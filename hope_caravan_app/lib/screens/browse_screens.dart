import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../clinical/catalog.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_chrome.dart';
import 'lab_screen.dart';
import 'patient_actions.dart';
import 'sync_settings_dialog.dart';

class _MoreItem {
  const _MoreItem(this.id, this.icon, this.en, this.ar);
  final String id;
  final IconData icon;
  final String en;
  final String ar;
}

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final clinical = <_MoreItem>[
      if (app.can('register')) const _MoreItem('register', Icons.person_add_alt_1, 'Register', 'تسجيل مريض'),
      if (app.can('clinic')) const _MoreItem('clinic', Icons.medical_services_outlined, 'Clinic', 'العيادة'),
      if (app.can('pharmacy')) const _MoreItem('pharmacy', Icons.medication_outlined, 'Pharmacy', 'الصيدلية'),
      if (app.can('lab')) const _MoreItem('lab', Icons.science_outlined, 'Laboratory', 'المختبر'),
      if (app.can('nutrition')) const _MoreItem('nutrition', Icons.monitor_weight_outlined, 'Nutrition', 'التغذية'),
      if (app.can('referrals')) const _MoreItem('referrals', Icons.local_hospital_outlined, 'Referrals', 'الإحالات'),
    ];
    final oversight = <_MoreItem>[
      if (app.can('directives')) const _MoreItem('directives', Icons.campaign_outlined, 'Medical directives', 'التوجيهات الطبية'),
      if (app.can('medical-reports')) const _MoreItem('medical-reports', Icons.fact_check_outlined, 'Medical reports', 'التقارير الطبية'),
      if (app.can('reports')) const _MoreItem('reports', Icons.insights_outlined, 'Donor insights', 'رؤى الممول'),
    ];
    final admin = <_MoreItem>[
      if (app.can('finance')) const _MoreItem('finance', Icons.account_balance_wallet_outlined, 'Finance', 'المالية'),
      if (app.can('settings')) const _MoreItem('settings', Icons.tune, 'System settings', 'إعدادات النظام'),
    ];
    final user = app.user;
    final initial = (user?.displayName(app.arabic) ?? '?').trim();
    return ModuleFrame(
      titleEn: 'More',
      titleAr: 'المزيد',
      onBack: () => app.openSection('dashboard'),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              key: const Key('more-screen'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: kHopeScreenPadding,
              children: [
                _profile(context, app, initial.isEmpty ? '?' : String.fromCharCodes(initial.runes.take(1))),
                const SizedBox(height: 14),
                _group(context, app, app.tr('Clinical', 'العمل السريري'), clinical),
                _group(context, app, app.tr('Oversight', 'الإشراف'), oversight),
                _group(context, app, app.tr('Administration', 'الإدارة'), admin),
                Text(app.tr('Account', 'الحساب'), style: TextStyle(fontWeight: FontWeight.w800, color: hopeMuted(context))),
                const SizedBox(height: 8),
                const HopeThemeSwitcher(),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  key: const Key('more-language'),
                  segments: const [
                    ButtonSegment(value: true, label: Text('العربية'), icon: Icon(Icons.translate)),
                    ButtonSegment(value: false, label: Text('English'), icon: Icon(Icons.language)),
                  ],
                  selected: {app.arabic},
                  onSelectionChanged: (value) {
                    if (value.first != app.arabic) app.toggleLanguage();
                  },
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const Key('more-sync-now'),
                  onPressed: () async {
                    final report = await app.syncNow();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(app.arabic ? report.messageAr : report.messageEn)),
                    );
                  },
                  icon: const Icon(Icons.sync),
                  label: Text(app.tr('Sync now', 'مزامنة الآن')),
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => showSyncSettingsDialog(context),
                    icon: const Icon(Icons.cloud_sync_outlined),
                    label: Text(app.tr('Sync settings', 'إعدادات المزامنة')),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.info_outline),
                  title: Text(app.tr('About', 'عن النظام')),
                  onTap: () => _about(context, app),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('more-logout'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFDECEC),
                  foregroundColor: HopeColors.red,
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () => confirmLogout(context),
                icon: const Icon(Icons.logout),
                label: Text(app.tr('Log out', 'تسجيل الخروج')),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _profile(BuildContext context, AppController app, String initial) {
    final user = app.user;
    return Card(
      key: const Key('more-profile'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: Theme.of(context).colorScheme.primary,
              child: Text(initial, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 20)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user?.displayName(app.arabic) ?? '',
                    key: const Key('more-profile-name'),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    key: const Key('more-role-badge'),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: HopeColors.blueSoft, borderRadius: BorderRadius.circular(20)),
                    child: Text(roleLabel(user?.role, app.arabic), style: const TextStyle(color: HopeColors.blue, fontWeight: FontWeight.w700, fontSize: 12)),
                  ),
                  const SizedBox(height: 6),
                  Text(app.siteLabel(app.workingSite), style: const TextStyle(color: HopeColors.muted)),
                  Text(app.brandingOrganization.name(app.arabic), style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _group(BuildContext context, AppController app, String title, List<_MoreItem> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    final forward = Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left : Icons.chevron_right;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, color: HopeColors.muted)),
          const SizedBox(height: 6),
          Card(
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    key: Key('more-item-${items[i].id}'),
                    leading: Icon(items[i].icon, color: Theme.of(context).colorScheme.primary),
                    title: Text(app.tr(items[i].en, items[i].ar)),
                    trailing: Icon(forward, color: HopeColors.muted),
                    onTap: () => items[i].id == 'settings' ? app.openSettings() : app.openSection(items[i].id),
                  ),
                ],
              ],
            ),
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
            '${app.brandingOrganization.name(false)}\nHOPE Caravan System V1.2.2\nEng. Fath Al-Rahman Gamareldin\nIDH Organization / Hajana\nTawila, El Fasher, El Geneina, Zalingei, Nyala\n+249 99 599 0007\nFtoohhaja35@gmail.com',
            '${app.brandingOrganization.name(true)}\nنظام قافلة الأمل الطبية — الإصدار 1.2.2\nم. فتح الرحمن قمرالدين\nمنظمة IDH / هجانة\nطويلة، الفاشر، الجنينة، زالنجي، نيالا\n+249 99 599 0007\nFtoohhaja35@gmail.com',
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

enum _PatientPane { register, clinic }

class _PatientDirectoryScreenState extends State<PatientDirectoryScreen> {
  String _query = '';
  _PatientPane _pane = _PatientPane.register;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return ModuleFrame(
      titleEn: 'Patients',
      titleAr: 'المرضى',
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: _paneButton(
                    key: const Key('patients-register'),
                    selected: _pane == _PatientPane.register,
                    label: app.tr('Patient register', 'سجل المرضى'),
                    onTap: () => setState(() => _pane = _PatientPane.register),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _paneButton(
                    key: const Key('patients-clinic'),
                    selected: _pane == _PatientPane.clinic,
                    label: app.tr('Clinic queue', 'طابور العيادة'),
                    onTap: () => setState(() => _pane = _PatientPane.clinic),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _pane == _PatientPane.register ? _register(app) : _clinic(app),
          ),
        ],
      ),
    );
  }

  Widget _paneButton({required Key key, required bool selected, required String label, required VoidCallback onTap}) {
    return Material(
      key: key,
      color: selected ? HopeColors.blue : const Color(0xFFE7EEF6),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: selected ? Colors.white : hopeInk(context), fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }

  Widget _register(AppController app) {
    final rows = app.search(_query);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: kHopeScreenPadding,
      children: [
        if (app.can('register')) ...[
          HopePillButton(
            key: const Key('new-patient'),
            label: app.tr('+ New Patient', '+ مريض جديد'),
            color: HopeColors.green,
            icon: Icons.person_add_alt_1,
            onPressed: () => app.openSection('register'),
          ),
          const SizedBox(height: 12),
        ],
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
            child: Column(
              children: [
                ListTile(
                  title: Text(patient.displayName(app.arabic), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${patient.id} · ${patient.ageLabel(app.arabic)} · ${patient.location ?? ''}'),
                  trailing: app.canManageLab
                      ? TextButton(
                          onPressed: () => showLabOrderDialog(context),
                          child: Text(app.tr('Lab', 'مختبر')),
                        )
                      : null,
                ),
                PatientCardActions(patient: patient),
              ],
            ),
          ),
      ],
    );
  }

  Widget _clinic(AppController app) {
    final queue = app.doctorQueue;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: kHopeScreenPadding,
      children: [
        Text(app.tr('Queue by urgency', 'الترتيب حسب الخطورة'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (queue.isEmpty) Text(app.tr('No one is waiting.', 'لا يوجد مرضى في الانتظار.')),
        for (final visit in queue)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Column(
              children: [
                ListTile(
                  onTap: app.can('clinic') ? () => app.openVisit(visit.id) : null,
                  title: Text(app.patientById(visit.patientId)?.displayName(app.arabic) ?? visit.patientId, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${app.patientById(visit.patientId)?.ageLabel(app.arabic) ?? ''} · ${visit.id}'),
                  trailing: Text(visit.triageColor ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                if (app.patientById(visit.patientId) != null) PatientCardActions(patient: app.patientById(visit.patientId)!),
              ],
            ),
          ),
      ],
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

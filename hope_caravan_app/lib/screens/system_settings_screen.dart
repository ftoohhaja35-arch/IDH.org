import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../clinical/catalog.dart';
import '../data/format.dart';
import '../models/records.dart';
import '../models/settings.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_chrome.dart';
import 'backup_actions.dart';
import 'finance_screen.dart';

class SystemSettingsScreen extends StatelessWidget {
  const SystemSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final requested = app.settingsInitialTab;
    final initial = requested < 0 ? 0 : (requested > 2 ? 2 : requested);
    return DefaultTabController(
      length: 3,
      initialIndex: initial,
      child: Column(
        children: [
          HopeModuleHeader(
            titleEn: 'System settings',
            titleAr: 'إعدادات النظام',
            onBack: () => app.openSection('dashboard'),
          ),
          Material(
            color: Colors.white,
            child: TabBar(
              isScrollable: true,
              tabs: [
                Tab(text: app.tr('System Control', 'التحكم العام')),
                Tab(text: app.tr('Finance & Budget', 'المالية والميزانية')),
                Tab(text: app.tr('Partners & Organizations', 'الشراكات والمنظمات')),
              ],
            ),
          ),
          const Expanded(
            child: TabBarView(
              children: [
                _ControlTab(),
                HopeRefresh(child: FinancePanel(readOnly: false)),
                _PartnersTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ControlTab extends StatefulWidget {
  const _ControlTab();

  @override
  State<_ControlTab> createState() => _ControlTabState();
}

class _ControlTabState extends State<_ControlTab> {
  final _nameEn = TextEditingController();
  final _nameAr = TextEditingController();
  final _epidemic = TextEditingController();
  final _stock = TextEditingController();
  final _expiry = TextEditingController();
  String _language = 'ar';
  bool _clinic = true;
  bool _pharmacy = true;
  bool _lab = true;
  bool _nutrition = true;
  bool _referrals = true;
  bool _reports = true;
  bool _autoSync = true;
  List<OperationalSite> _sites = const [];
  var _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    final settings = context.read<AppController>().settings;
    _nameEn.text = settings.appNameEn;
    _nameAr.text = settings.appNameAr;
    _language = settings.defaultLanguage;
    _clinic = settings.moduleClinic;
    _pharmacy = settings.modulePharmacy;
    _lab = settings.moduleLab;
    _nutrition = settings.moduleNutrition;
    _referrals = settings.moduleReferrals;
    _reports = settings.moduleDonorReport;
    _autoSync = settings.autoSyncOnWrite;
    _epidemic.text = '${settings.epidemicAlertThreshold}';
    _stock.text = '${settings.lowStockThreshold}';
    _expiry.text = '${settings.expiryWarningDays}';
    _sites = [...settings.sites];
    _ready = true;
  }

  @override
  void dispose() {
    _nameEn.dispose();
    _nameAr.dispose();
    _epidemic.dispose();
    _stock.dispose();
    _expiry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return HopeRefresh(
      child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        const HopeThemeSwitcher(),
        const SizedBox(height: 16),
        Text(app.tr('Display name', 'اسم العرض'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        TextField(controller: _nameEn, decoration: InputDecoration(labelText: app.tr('English name', 'الاسم بالإنجليزية'))),
        const SizedBox(height: 8),
        TextField(controller: _nameAr, decoration: InputDecoration(labelText: app.tr('Arabic name', 'الاسم بالعربية'))),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _language,
          decoration: InputDecoration(labelText: app.tr('Default language', 'اللغة الافتراضية')),
          items: [
            DropdownMenuItem(value: 'ar', child: Text(app.tr('Arabic', 'العربية'))),
            DropdownMenuItem(value: 'en', child: Text(app.tr('English', 'الإنجليزية'))),
          ],
          onChanged: (value) => setState(() => _language = value ?? 'ar'),
        ),
        const SizedBox(height: 16),
        Text(app.tr('Operational sites', 'المواقع التشغيلية'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(
          app.tr('The five Darfur sites are already listed. Add a site or turn one off.', 'مواقع دارفور الخمسة موجودة. أضف موقعاً أو أوقف موقعاً.'),
          style: const TextStyle(color: HopeColors.muted),
        ),
        for (var i = 0; i < _sites.length; i++)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${_sites[i].label(app.arabic)} · ${_sites[i].code}'),
            subtitle: Text(_sites[i].id),
            value: _sites[i].enabled,
            onChanged: (on) => setState(() {
              _sites[i] = OperationalSite(
                id: _sites[i].id,
                en: _sites[i].en,
                ar: _sites[i].ar,
                code: _sites[i].code,
                enabled: on,
                camps: _sites[i].camps,
                hospital: _sites[i].hospital,
              );
            }),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: () => _addSite(app),
            icon: const Icon(Icons.add_location_alt_outlined),
            label: Text(app.tr('Add site', 'إضافة موقع')),
          ),
        ),
        const SizedBox(height: 16),
        Text(app.tr('Modules', 'الوحدات'), style: const TextStyle(fontWeight: FontWeight.w800)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(app.tr('Clinic', 'العيادة')), value: _clinic, onChanged: (v) => setState(() => _clinic = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(app.tr('Pharmacy', 'الصيدلية')), value: _pharmacy, onChanged: (v) => setState(() => _pharmacy = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(app.tr('Laboratory', 'المختبر')), value: _lab, onChanged: (v) => setState(() => _lab = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(app.tr('Nutrition', 'التغذية')), value: _nutrition, onChanged: (v) => setState(() => _nutrition = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(app.tr('Referrals', 'الإحالات')), value: _referrals, onChanged: (v) => setState(() => _referrals = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(app.tr('Donor report', 'تقرير الممول')), value: _reports, onChanged: (v) => setState(() => _reports = v)),
        const SizedBox(height: 8),
        Text(app.tr('Thresholds', 'الحدود التشغيلية'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        TextField(controller: _epidemic, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: app.tr('Epidemic alert case threshold', 'حد تنبيه الوباء (عدد الحالات)'))),
        const SizedBox(height: 8),
        TextField(controller: _stock, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: app.tr('Low-stock threshold', 'حد انخفاض المخزون'))),
        const SizedBox(height: 8),
        TextField(controller: _expiry, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: app.tr('Expiry warning days', 'أيام التنبيه قبل انتهاء الصلاحية'))),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(app.tr('Auto-sync on write', 'مزامنة تلقائية عند الحفظ')),
          subtitle: Text(app.tr('Turn off to keep changes on the device until Sync now.', 'أوقفها لتبقى التغييرات على الجهاز حتى تضغط مزامنة الآن.')),
          value: _autoSync,
          onChanged: (value) => setState(() => _autoSync = value),
        ),
        const SizedBox(height: 8),
        FilledButton(onPressed: () => _save(app), child: Text(app.tr('Save system control', 'حفظ التحكم العام'))),
        const SizedBox(height: 20),
        const BackupActions(),
        const SizedBox(height: 20),
        Text(app.tr('User management', 'إدارة المستخدمين'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            onPressed: () => _userDialog(context, app, null),
            icon: const Icon(Icons.person_add_alt_1),
            label: Text(app.tr('New user', 'مستخدم جديد')),
          ),
        ),
        for (final user in app.snapshot?.users ?? const <AppUser>[]) _userTile(context, app, user),
      ],
      ),
    );
  }

  Future<void> _addSite(AppController app) async {
    final created = await showDialog<OperationalSite>(
      context: context,
      builder: (context) => _SiteDialog(app: app),
    );
    if (created == null) return;
    setState(() => _sites = [..._sites, created]);
  }

  Future<void> _save(AppController app) async {
    final epidemic = int.tryParse(_epidemic.text.trim());
    final stock = int.tryParse(_stock.text.trim());
    final expiry = int.tryParse(_expiry.text.trim());
    if (epidemic == null || stock == null || expiry == null) {
      showMessage(context, app.tr('Thresholds must be numbers.', 'الحدود يجب أن تكون أرقاماً.'));
      return;
    }
    final current = app.settings;
    await app.saveSettings(
      current.copyWith(
        appNameEn: _nameEn.text,
        appNameAr: _nameAr.text,
        defaultLanguage: _language,
        sites: _sites,
        moduleClinic: _clinic,
        modulePharmacy: _pharmacy,
        moduleLab: _lab,
        moduleNutrition: _nutrition,
        moduleReferrals: _referrals,
        moduleDonorReport: _reports,
        epidemicAlertThreshold: epidemic,
        lowStockThreshold: stock,
        expiryWarningDays: expiry,
        autoSyncOnWrite: _autoSync,
      ),
      applyLanguage: true,
    );
  }

  Widget _userTile(BuildContext context, AppController app, AppUser user) {
    final org = app.organizationById(user.organizationId);
    return Card(
      child: ListTile(
        title: Text(user.displayName(app.arabic)),
        subtitle: Text('${user.username} · ${user.role} · ${user.site}${org == null ? '' : ' · ${org.shortCode}'}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(
              value: user.active,
              onChanged: (value) => app.updateUser(id: user.id, active: value),
            ),
            IconButton(onPressed: () => _userDialog(context, app, user), icon: const Icon(Icons.edit_outlined)),
            IconButton(onPressed: () => _resetPassword(context, app, user), icon: const Icon(Icons.key_outlined)),
          ],
        ),
      ),
    );
  }

  Future<void> _resetPassword(BuildContext context, AppController app, AppUser user) async {
    final password = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(app.tr('Reset password', 'إعادة تعيين كلمة السر')),
        content: TextField(
          controller: password,
          obscureText: true,
          decoration: InputDecoration(labelText: app.tr('New password', 'كلمة السر الجديدة')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(app.tr('Cancel', 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(app.tr('Save', 'حفظ'))),
        ],
      ),
    );
    final next = password.text;
    password.dispose();
    if (ok == true) await app.resetUserPassword(id: user.id, password: next);
  }

  Future<void> _userDialog(BuildContext context, AppController app, AppUser? existing) async {
    final saved = await showDialog<_UserDraft>(
      context: context,
      builder: (context) => _UserDialog(app: app, existing: existing),
    );
    if (saved == null) return;
    if (existing == null) {
      await app.createUser({
        'nameAr': saved.nameAr,
        'nameEn': saved.nameEn,
        'role': saved.role,
        'site': saved.site,
        'username': saved.username,
        'password': saved.password,
        'organizationId': saved.organizationId,
        'active': saved.active,
      });
      return;
    }
    await app.updateUser(
      id: existing.id,
      role: saved.role,
      site: saved.site,
      organizationId: saved.organizationId,
      active: saved.active,
      clearOrganization: saved.organizationId == null,
    );
  }
}

class _SiteDialog extends StatefulWidget {
  const _SiteDialog({required this.app});
  final AppController app;

  @override
  State<_SiteDialog> createState() => _SiteDialogState();
}

class _SiteDialogState extends State<_SiteDialog> {
  final _id = TextEditingController();
  final _en = TextEditingController();
  final _ar = TextEditingController();
  final _code = TextEditingController();
  final _hospital = TextEditingController();

  @override
  void dispose() {
    _id.dispose();
    _en.dispose();
    _ar.dispose();
    _code.dispose();
    _hospital.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return AlertDialog(
      title: Text(app.tr('Add site', 'إضافة موقع')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _en, decoration: InputDecoration(labelText: app.tr('English name', 'الاسم بالإنجليزية'))),
            TextField(controller: _ar, decoration: InputDecoration(labelText: app.tr('Arabic name', 'الاسم بالعربية'))),
            TextField(controller: _id, decoration: InputDecoration(labelText: app.tr('Site id', 'معرّف الموقع'))),
            TextField(controller: _code, decoration: InputDecoration(labelText: app.tr('Code (2–6 letters)', 'الرمز (2–6 حروف)'))),
            TextField(controller: _hospital, decoration: InputDecoration(labelText: app.tr('Referral hospital', 'مستشفى الإحالة'))),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(app.tr('Cancel', 'إلغاء'))),
        FilledButton(
          onPressed: () {
            final id = _id.text.trim().isEmpty ? _en.text.trim() : _id.text.trim();
            if (id.isEmpty || _en.text.trim().isEmpty || _ar.text.trim().isEmpty) return;
            Navigator.pop(
              context,
              OperationalSite(
                id: id,
                en: _en.text.trim(),
                ar: _ar.text.trim(),
                code: _code.text.trim().toUpperCase(),
                enabled: true,
                hospital: _hospital.text.trim(),
              ),
            );
          },
          child: Text(app.tr('Add', 'إضافة')),
        ),
      ],
    );
  }
}

class _UserDraft {
  const _UserDraft({
    required this.nameAr,
    required this.nameEn,
    required this.username,
    required this.password,
    required this.role,
    required this.site,
    required this.organizationId,
    required this.active,
  });

  final String nameAr;
  final String nameEn;
  final String username;
  final String password;
  final String role;
  final String site;
  final String? organizationId;
  final bool active;
}

class _UserDialog extends StatefulWidget {
  const _UserDialog({required this.app, required this.existing});
  final AppController app;
  final AppUser? existing;

  @override
  State<_UserDialog> createState() => _UserDialogState();
}

class _UserDialogState extends State<_UserDialog> {
  late final TextEditingController _nameAr;
  late final TextEditingController _nameEn;
  late final TextEditingController _username;
  late final TextEditingController _password;
  late String _role;
  late String _site;
  String? _orgId;
  late bool _active;

  @override
  void initState() {
    super.initState();
    final user = widget.existing;
    _nameAr = TextEditingController(text: user?.fullName ?? '');
    _nameEn = TextEditingController(text: user?.fullNameEn ?? '');
    _username = TextEditingController(text: user?.username ?? '');
    _password = TextEditingController();
    _role = user?.role ?? 'Nurse';
    _site = user?.site ?? widget.app.operationalSites.first.id;
    _orgId = user?.organizationId;
    _active = user?.active ?? true;
  }

  @override
  void dispose() {
    _nameAr.dispose();
    _nameEn.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final editing = widget.existing != null;
    return AlertDialog(
      title: Text(editing ? app.tr('Edit user', 'تعديل المستخدم') : app.tr('New user', 'مستخدم جديد')),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: _nameAr, decoration: InputDecoration(labelText: app.tr('Arabic name', 'الاسم بالعربية'))),
              const SizedBox(height: 8),
              TextField(controller: _nameEn, decoration: InputDecoration(labelText: app.tr('English name', 'الاسم بالإنجليزية'))),
              if (!editing) ...[
                const SizedBox(height: 8),
                TextField(controller: _username, decoration: InputDecoration(labelText: app.tr('Username', 'اسم المستخدم'))),
                const SizedBox(height: 8),
                TextField(
                  controller: _password,
                  obscureText: true,
                  decoration: InputDecoration(labelText: app.tr('Password', 'كلمة السر')),
                ),
              ],
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: InputDecoration(labelText: app.tr('Role', 'الدور')),
                items: [for (final role in kRoles) DropdownMenuItem(value: role.id, child: Text(app.arabic ? role.ar : role.en))],
                onChanged: (value) => setState(() => _role = value ?? _role),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _site,
                decoration: InputDecoration(labelText: app.tr('Site', 'الموقع')),
                items: [
                  DropdownMenuItem(value: 'All', child: Text(app.tr('All sites', 'كل المواقع'))),
                  for (final site in app.settings.sites) DropdownMenuItem(value: site.id, child: Text(site.label(app.arabic))),
                ],
                onChanged: (value) => setState(() => _site = value ?? _site),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                initialValue: _orgId,
                decoration: InputDecoration(labelText: app.tr('Organization', 'المنظمة')),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(app.tr('None', 'بدون'))),
                  for (final org in app.organizations) DropdownMenuItem(value: org.id, child: Text(org.name(app.arabic))),
                ],
                onChanged: (value) => setState(() => _orgId = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(app.tr('Active', 'نشط')),
                value: _active,
                onChanged: (value) => setState(() => _active = value),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(app.tr('Cancel', 'إلغاء'))),
        FilledButton(
          onPressed: () {
            Navigator.pop(
              context,
              _UserDraft(
                nameAr: _nameAr.text,
                nameEn: _nameEn.text,
                username: _username.text,
                password: _password.text,
                role: _role,
                site: _site,
                organizationId: _orgId,
                active: _active,
              ),
            );
          },
          child: Text(app.tr('Save', 'حفظ')),
        ),
      ],
    );
  }
}

class _PartnersTab extends StatelessWidget {
  const _PartnersTab();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final active = app.settings.activeOrganizationId;
    final known = app.organizations.any((org) => org.id == active) ? active : app.brandingOrganization.id;
    return HopeRefresh(
      child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Text(app.tr('Active organization on this device', 'المنظمة النشطة على هذا الجهاز'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          key: ValueKey(known),
          initialValue: known,
          items: [
            for (final org in app.organizations) DropdownMenuItem(value: org.id, child: Text(org.name(app.arabic))),
          ],
          onChanged: (value) {
            if (value != null) app.setActiveOrganization(value);
          },
        ),
        const SizedBox(height: 8),
        Text(
          app.tr(
            'Staff linked to an organization see that logo and color when they sign in. An admin preview follows the choice above.',
            'موظف المنظمة المرتبطة بحسابه يرى شعارها ولونها عند الدخول. معاينة المدير تتبع الاختيار أعلاه.',
          ),
          style: const TextStyle(color: HopeColors.muted),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            onPressed: () => _edit(context, app, null),
            icon: const Icon(Icons.add_business_outlined),
            label: Text(app.tr('Add organization', 'إضافة منظمة')),
          ),
        ),
        for (final org in app.organizations) _orgTile(context, app, org),
      ],
      ),
    );
  }

  Widget _orgTile(BuildContext context, AppController app, Organization org) {
    final color = colorFromHex(org.primaryColor);
    final builtIn = org.id == kHopeOrgId;
    return Card(
      child: ListTile(
        leading: CircleAvatar(backgroundColor: color, child: Text(org.shortCode.isEmpty ? '?' : org.shortCode.substring(0, 1), style: const TextStyle(color: Colors.white))),
        title: Text(org.name(app.arabic)),
        subtitle: Text(
          builtIn
              ? '${org.shortCode} · ${org.partnershipStatus}\n${app.tr('Built-in HOPE organization. It cannot be deleted.', 'منظمة الأمل المدمجة. لا يمكن حذفها.')}'
              : '${org.shortCode} · ${org.partnershipStatus}${org.isPrimary ? ' · ${app.tr('Primary', 'أساسية')}' : ''}',
        ),
        isThreeLine: builtIn,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(onPressed: () => _edit(context, app, org), icon: const Icon(Icons.edit_outlined)),
            if (!builtIn)
              IconButton(
                key: Key('org-delete-${org.id}'),
                tooltip: app.tr('Delete', 'حذف'),
                onPressed: () => _confirmDeleteOrg(context, app, org),
                icon: const Icon(Icons.delete_outline, color: HopeColors.red),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteOrg(BuildContext context, AppController app, Organization org) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(app.tr('Delete organization', 'حذف المنظمة')),
        content: Text(
          app.tr(
            'Delete ${org.name(false)}? Staff and finance rows linked to it will be detached. If it is the active organization, HOPE becomes active.',
            'حذف ${org.name(true)}؟ ستُفصل حسابات الموظفين والقيود المالية المرتبطة بها. إذا كانت المنظمة النشطة، تعود قافلة الأمل.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(app.tr('Cancel', 'إلغاء'))),
          FilledButton(
            key: const Key('confirm-delete-org'),
            style: FilledButton.styleFrom(backgroundColor: HopeColors.red),
            onPressed: () => Navigator.pop(context, true),
            child: Text(app.tr('Delete', 'حذف')),
          ),
        ],
      ),
    );
    if (yes == true) await app.deleteOrganization(org.id);
  }

  Future<void> _edit(BuildContext context, AppController app, Organization? existing) async {
    final saved = await showDialog<Organization>(
      context: context,
      builder: (context) => _OrgDialog(app: app, existing: existing),
    );
    if (saved != null) await app.saveOrganization(saved);
  }
}

class _OrgDialog extends StatefulWidget {
  const _OrgDialog({required this.app, required this.existing});
  final AppController app;
  final Organization? existing;

  @override
  State<_OrgDialog> createState() => _OrgDialogState();
}

class _OrgDialogState extends State<_OrgDialog> {
  late final TextEditingController _nameEn;
  late final TextEditingController _nameAr;
  late final TextEditingController _code;
  late final TextEditingController _subEn;
  late final TextEditingController _subAr;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late String _primary;
  late String _secondary;
  late String _status;
  late bool _cobrand;
  late bool _primaryOrg;
  String? _logo;

  @override
  void initState() {
    super.initState();
    final org = widget.existing;
    _nameEn = TextEditingController(text: org?.nameEn ?? '');
    _nameAr = TextEditingController(text: org?.nameAr ?? '');
    _code = TextEditingController(text: org?.shortCode ?? '');
    _subEn = TextEditingController(text: org?.subtitleEn ?? '');
    _subAr = TextEditingController(text: org?.subtitleAr ?? '');
    _email = TextEditingController(text: org?.contactEmail ?? '');
    _phone = TextEditingController(text: org?.contactPhone ?? '');
    _primary = org?.primaryColor ?? kHopePrimary;
    _secondary = org?.secondaryColor ?? kHopeSecondary;
    _status = org?.partnershipStatus ?? 'Active';
    _cobrand = org?.showHopeCobrand ?? true;
    _primaryOrg = org?.isPrimary ?? false;
    _logo = org?.logoData;
  }

  @override
  void dispose() {
    _nameEn.dispose();
    _nameAr.dispose();
    _code.dispose();
    _subEn.dispose();
    _subAr.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final preview = decodeLogoData(_logo);
    return AlertDialog(
      title: Text(widget.existing == null ? app.tr('New organization', 'منظمة جديدة') : app.tr('Edit organization', 'تعديل المنظمة')),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (preview != null) Image.memory(preview, height: 72, gaplessPlayback: true) else const Icon(Icons.apartment, size: 48),
              const SizedBox(height: 8),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickLogo,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(app.tr('Logo from gallery', 'شعار من المعرض')),
                  ),
                  const SizedBox(width: 8),
                  if (_logo != null)
                    TextButton(onPressed: () => setState(() => _logo = null), child: Text(app.tr('Use HOPE logo', 'شعار الأمل'))),
                ],
              ),
              const SizedBox(height: 8),
              TextField(controller: _nameEn, decoration: InputDecoration(labelText: app.tr('English name', 'الاسم بالإنجليزية'))),
              const SizedBox(height: 8),
              TextField(controller: _nameAr, decoration: InputDecoration(labelText: app.tr('Arabic name', 'الاسم بالعربية'))),
              const SizedBox(height: 8),
              TextField(controller: _code, decoration: InputDecoration(labelText: app.tr('Short code', 'الرمز المختصر'))),
              const SizedBox(height: 8),
              TextField(controller: _subEn, decoration: InputDecoration(labelText: app.tr('English tagline', 'الشعار النصي بالإنجليزية'))),
              const SizedBox(height: 8),
              TextField(controller: _subAr, decoration: InputDecoration(labelText: app.tr('Arabic tagline', 'الشعار النصي بالعربية'))),
              const SizedBox(height: 8),
              Align(alignment: AlignmentDirectional.centerStart, child: Text(app.tr('Primary color', 'اللون الرئيسي'))),
              Wrap(
                spacing: 8,
                children: [
                  for (final hex in kBrandSwatches)
                    GestureDetector(
                      onTap: () => setState(() => _primary = hex),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: colorFromHex(hex),
                          shape: BoxShape.circle,
                          border: Border.all(color: _primary == hex ? Colors.black : Colors.transparent, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Align(alignment: AlignmentDirectional.centerStart, child: Text(app.tr('Accent color', 'لون التمييز'))),
              Wrap(
                spacing: 8,
                children: [
                  for (final hex in kBrandSwatches)
                    GestureDetector(
                      onTap: () => setState(() => _secondary = hex),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: colorFromHex(hex),
                          shape: BoxShape.circle,
                          border: Border.all(color: _secondary == hex ? Colors.black : Colors.transparent, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(controller: _email, decoration: InputDecoration(labelText: app.tr('Email', 'البريد'))),
              const SizedBox(height: 8),
              TextField(controller: _phone, decoration: InputDecoration(labelText: app.tr('Phone', 'الهاتف'))),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: InputDecoration(labelText: app.tr('Partnership status', 'حالة الشراكة')),
                items: [for (final status in kPartnershipStatuses) DropdownMenuItem(value: status, child: Text(status))],
                onChanged: (value) => setState(() => _status = value ?? 'Active'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(app.tr('Powered by HOPE Caravan / IDH', 'بدعم قافلة الأمل / IDH')),
                value: _cobrand,
                onChanged: (value) => setState(() => _cobrand = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(app.tr('Primary organization', 'المنظمة الأساسية')),
                value: _primaryOrg,
                onChanged: (value) => setState(() => _primaryOrg = value),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(app.tr('Cancel', 'إلغاء'))),
        FilledButton(onPressed: _submit, child: Text(app.tr('Save', 'حفظ'))),
      ],
    );
  }

  Future<void> _pickLogo() async {
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 480, imageQuality: 50);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final encoded = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      if (encoded.length > 180000) {
        if (mounted) {
          final app = widget.app;
          showMessage(context, app.tr('That image is too large. Try a smaller logo.', 'الصورة كبيرة. جرّب شعاراً أصغر.'));
        }
        return;
      }
      if (mounted) setState(() => _logo = encoded);
    } catch (_) {
      if (!mounted) return;
      showMessage(context, widget.app.tr('Could not open the gallery.', 'تعذر فتح معرض الصور.'));
    }
  }

  void _submit() {
    final current = widget.existing;
    Navigator.pop(
      context,
      Organization(
        id: current?.id ?? newId('ORG'),
        nameEn: _nameEn.text,
        nameAr: _nameAr.text,
        shortCode: _code.text,
        subtitleEn: _subEn.text,
        subtitleAr: _subAr.text,
        primaryColor: _primary,
        secondaryColor: _secondary,
        logoData: _logo,
        contactEmail: _email.text,
        contactPhone: _phone.text,
        partnershipStatus: _status,
        showHopeCobrand: _cobrand,
        isPrimary: _primaryOrg,
        updatedAt: current?.updatedAt,
      ),
    );
  }
}

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

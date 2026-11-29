import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../clinical/catalog.dart';
import '../models/settings.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String _site = 'Tawila';
  String _role = 'Doctor';
  final _password = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final wide = MediaQuery.sizeOf(context).width > 720;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  if (app.organizations.isNotEmpty) ...[
                    DropdownButton<String>(
                      key: const Key('login-org-switcher'),
                      value: app.brandingOrganization.id,
                      isExpanded: true,
                      items: [
                        for (final org in app.organizations)
                          DropdownMenuItem(
                            value: org.id,
                            child: Text(org.name(app.arabic)),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) app.setActiveOrganization(value);
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
                  HopeLogo(height: 180, bytes: app.customLogoBytes),
                  const SizedBox(height: 8),
                  Text(
                    app.brandName,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    app.brandingOrganization.subtitle(app.arabic) ??
                        app.tr('Offline register for the Darfur caravan', 'سجل القافلة الطبية في دارفور — يعمل بدون إنترنت'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: HopeColors.muted, fontWeight: FontWeight.w600),
                  ),
                  if (app.brandingOrganization.showHopeCobrand && app.brandingOrganization.id != kHopeOrgId)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        app.tr('Powered by HOPE Caravan / IDH', 'بدعم قافلة الأمل / IDH'),
                        style: const TextStyle(color: HopeColors.muted, fontSize: 12),
                      ),
                    ),
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: HopeColors.bg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: HopeColors.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(app.tr('Site', 'الموقع'), style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final site in app.operationalSites)
                              ChoiceChip(
                                label: Text(site.label(app.arabic)),
                                selected: _site == site.id,
                                onSelected: (_) => setState(() => _site = site.id),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(app.tr('Role', 'الدور'), style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final role in kRoles)
                              ChoiceChip(
                                label: Text(app.arabic ? role.ar : role.en),
                                selected: _role == role.id,
                                onSelected: (_) => setState(() => _role = role.id),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _password,
                          obscureText: _obscure,
                          onSubmitted: (_) => _submit(app),
                          decoration: InputDecoration(
                            labelText: app.tr('Password', 'كلمة السر'),
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => _obscure = !_obscure),
                              icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: app.busy ? null : () => _submit(app),
                            child: Text(app.busy ? '...' : app.tr('Sign in', 'دخول')),
                          ),
                        ),
                        if ((app.bannerEn ?? '').isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(bannerText(app), style: const TextStyle(color: HopeColors.red, fontWeight: FontWeight.w700)),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          app.tr(
                            'Each account has its own password. An admin can reset it in System settings.',
                            'لكل حساب كلمة سر خاصة. المدير يعيد تعيينها من إعدادات النظام.',
                          ),
                          style: const TextStyle(color: HopeColors.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: app.toggleLanguage,
                    icon: const Icon(Icons.language),
                    label: Text(app.arabic ? 'English' : 'العربية'),
                  ),
                  if (wide) const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit(AppController app) async {
    final known = app.operationalSites.any((site) => site.id == _site);
    final site = known || app.operationalSites.isEmpty ? _site : app.operationalSites.first.id;
    await app.login(site: site, role: _role, password: _password.text);
  }
}

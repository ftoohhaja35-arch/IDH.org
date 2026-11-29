import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../clinical/catalog.dart';
import '../security/password.dart';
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
                  const HopeLogo(height: 210),
                  const SizedBox(height: 8),
                  Text(
                    app.tr('Offline register for the Darfur caravan', 'سجل القافلة الطبية في دارفور — يعمل بدون إنترنت'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: HopeColors.muted, fontWeight: FontWeight.w600),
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
                            for (final site in kSites)
                              ChoiceChip(
                                label: Text(app.arabic ? site.ar : site.en),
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
                          app.tr('Training password: $kDemoPassword', 'كلمة سر التدريب: $kDemoPassword'),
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
    await app.login(site: _site, role: _role, password: _password.text);
  }
}

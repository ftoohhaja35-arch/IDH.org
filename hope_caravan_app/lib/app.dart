import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'screens/login_screen.dart';
import 'screens/shell.dart';
import 'state/app_controller.dart';
import 'theme/hope_theme.dart';

class HopeApp extends StatelessWidget {
  const HopeApp({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AppController>.value(
      value: controller,
      child: ListenableBuilder(
        listenable: controller.chrome,
        builder: (context, _) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: controller.brandName,
            theme: HopeTheme.light(
              primary: controller.brandPrimary,
              secondary: controller.brandSecondary,
            ),
            darkTheme: HopeTheme.dark(),
            themeMode: controller.themeMode,
            locale: Locale(controller.arabic ? 'ar' : 'en'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: !controller.ready
                ? const _Splash()
                : controller.user == null
                    ? const LoginScreen()
                    : const AppShell(),
          );
        },
      ),
    );
  }
}

class HopeErrorApp extends StatelessWidget {
  const HopeErrorApp({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('HOPE Caravan could not start.\n$message', textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}

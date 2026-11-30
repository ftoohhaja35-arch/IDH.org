import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../clinical/catalog.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import 'hope_widgets.dart';

/// Extra space so the last card never sits under the bottom navigation bar.
const EdgeInsets kHopeScreenPadding = EdgeInsets.fromLTRB(16, 16, 16, 96);

Future<void> confirmLogout(BuildContext context) async {
  final app = context.read<AppController>();
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(app.tr('Log out', 'تسجيل الخروج')),
      content: Text(app.tr('Sign out of this account?', 'هل تريد تسجيل الخروج من هذا الحساب؟')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(app.tr('Cancel', 'إلغاء'))),
        FilledButton(
          key: const Key('confirm-logout'),
          style: FilledButton.styleFrom(backgroundColor: HopeColors.red),
          onPressed: () => Navigator.pop(context, true),
          child: Text(app.tr('Log out', 'تسجيل الخروج')),
        ),
      ],
    ),
  );
  if (yes == true) await app.logout();
}

class HopeThemeSwitcher extends StatelessWidget {
  const HopeThemeSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final options = <(ThemeMode, String, String, IconData)>[
      (ThemeMode.light, 'Light', 'فاتح', Icons.light_mode_outlined),
      (ThemeMode.dark, 'Dark', 'داكن', Icons.dark_mode_outlined),
      (ThemeMode.system, 'System', 'حسب النظام', Icons.brightness_auto),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(app.tr('Appearance', 'المظهر'), style: TextStyle(fontWeight: FontWeight.w800, color: hopeMuted(context))),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: _themeOption(context, app, options[i])),
            ],
          ],
        ),
      ],
    );
  }

  Widget _themeOption(BuildContext context, AppController app, (ThemeMode, String, String, IconData) option) {
    final selected = app.themeMode == option.$1;
    final key = switch (option.$1) {
      ThemeMode.light => 'theme-mode-light',
      ThemeMode.dark => 'theme-mode-dark',
      ThemeMode.system => 'theme-mode-system',
    };
    return Material(
      key: Key(key),
      color: selected ? Theme.of(context).colorScheme.primary : (hopeIsDark(context) ? HopeColors.navyField : const Color(0xFFE7EEF6)),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => app.setThemeMode(option.$1),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(
            children: [
              Icon(option.$4, size: 18, color: selected ? Theme.of(context).colorScheme.onPrimary : hopeInk(context)),
              const SizedBox(height: 4),
              Text(
                app.tr(option.$2, option.$3),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  color: selected ? Theme.of(context).colorScheme.onPrimary : hopeInk(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HopeHeaderShell extends StatelessWidget {
  const HopeHeaderShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final brand = hopeHeaderColor(context.watch<AppController>().brandPrimary);
    final top = Color.lerp(brand, Colors.black, 0.28) ?? brand;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, brand],
        ),
      ),
      child: child,
    );
  }
}

Future<void> runHopeRefresh(BuildContext context) async {
  final app = context.read<AppController>();
  final outcome = await app.refreshNow();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 3),
      content: Text(app.arabic ? outcome.messageAr : outcome.messageEn),
    ),
  );
}

class HopeRefresh extends StatelessWidget {
  const HopeRefresh({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: Theme.of(context).colorScheme.primary,
      onRefresh: () => runHopeRefresh(context),
      child: child,
    );
  }
}

class HopeModuleHeader extends StatelessWidget {
  const HopeModuleHeader({
    super.key,
    required this.titleEn,
    required this.titleAr,
    this.onBack,
    this.subtitle,
  });

  final String titleEn;
  final String titleAr;
  final VoidCallback? onBack;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return HopeHeaderShell(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
          child: Row(
            children: [
              if (onBack != null)
                IconButton(
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  tooltip: app.tr('Back', 'رجوع'),
                )
              else
                const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titleEn, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
                    Text(titleAr, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12)),
                  ],
                ),
              ),
              IconButton(
                key: const Key('appbar-logout'),
                tooltip: app.tr('Log out', 'تسجيل الخروج'),
                onPressed: () => confirmLogout(context),
                icon: const Icon(Icons.logout, color: Colors.white),
              ),
              IconButton(
                key: const Key('app-refresh'),
                tooltip: app.tr('Refresh', 'تحديث'),
                onPressed: () => runHopeRefresh(context),
                icon: const Icon(Icons.refresh, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HopeDashboardHeader extends StatelessWidget {
  const HopeDashboardHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final org = app.brandingOrganization;
    final title = app.arabic ? org.name(true) : org.name(false);
    final role = roleLabel(app.user?.role, app.arabic);
    final site = app.siteLabel(app.workingSite);
    return HopeHeaderShell(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                padding: const EdgeInsets.all(6),
                child: HopeLogo(height: 36, bytes: app.customLogoBytes),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                    Text('$role · $site', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
              IconButton(
                key: const Key('dashboard-logout'),
                tooltip: app.tr('Log out', 'تسجيل الخروج'),
                onPressed: () => confirmLogout(context),
                icon: const Icon(Icons.logout, color: Colors.white),
              ),
              IconButton(
                key: const Key('app-refresh'),
                tooltip: app.tr('Refresh', 'تحديث'),
                onPressed: () => runHopeRefresh(context),
                icon: const Icon(Icons.refresh, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ModuleFrame extends StatelessWidget {
  const ModuleFrame({
    super.key,
    required this.titleEn,
    required this.titleAr,
    required this.child,
    this.onBack,
    this.subtitle,
  });

  final String titleEn;
  final String titleAr;
  final Widget child;
  final VoidCallback? onBack;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return Column(
      children: [
        HopeModuleHeader(
          titleEn: titleEn,
          titleAr: titleAr,
          subtitle: subtitle,
          onBack: onBack ?? () => app.openSection('dashboard'),
        ),
        Expanded(child: HopeRefresh(child: child)),
      ],
    );
  }
}

class HopePillButton extends StatelessWidget {
  const HopePillButton({
    super.key,
    required this.label,
    required this.color,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final Color color;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final style = FilledButton.styleFrom(
      backgroundColor: color,
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(52),
      textStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800, fontSize: 16),
      shape: const StadiumBorder(),
    );
    if (icon == null) {
      return SizedBox(width: double.infinity, child: FilledButton(style: style, onPressed: onPressed, child: Text(label)));
    }
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(style: style, onPressed: onPressed, icon: Icon(icon), label: Text(label)),
    );
  }
}

class HopeSummaryCard extends StatelessWidget {
  const HopeSummaryCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.tint,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final dark = hopeIsDark(context);
    final card = dark ? Color.alphaBlend(color.withValues(alpha: 0.28), HopeColors.navyCard) : tint;
    final fg = dark ? (Color.lerp(color, Colors.white, 0.42) ?? color) : color;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: fg.withValues(alpha: 0.28)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.28 : 0.08), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: hopeIsDark(context) ? HopeColors.navyField : Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: hopeIsDark(context) ? Color.lerp(color, Colors.white, 0.35)! : color, size: 20),
          ),
          const Spacer(),
          Text(value, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: fg, height: 1)),
          const SizedBox(height: 4),
          Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 13)),
        ],
      ),
    );
  }
}

class HopeSectionPill extends StatelessWidget {
  const HopeSectionPill({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.secondary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(28)),
      child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
    );
  }
}

class HopeSiteChip extends StatelessWidget {
  const HopeSiteChip({
    super.key,
    required this.label,
    required this.selected,
    this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) {
    final dark = hopeIsDark(context);
    final background = selected ? (dark ? HopeColors.greenDark : HopeColors.blue) : (dark ? const Color(0xFF1E3A5F) : const Color(0xFFE7EEF6));
    final foreground = selected ? Colors.white : (dark ? HopeColors.inkOnDark : HopeColors.ink);
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onSelected,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36, minWidth: 72),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? HopeColors.blue : const Color(0xFFC5D0E0)),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: foreground, fontWeight: FontWeight.w700, fontSize: 13, height: 1.2),
          ),
        ),
      ),
    );
  }
}

String sitePillLabel(String id, String en, String ar, bool arabic) {
  if (arabic) return ar.isEmpty ? en : ar;
  return switch (id) {
    'El Fasher' => 'Fasher',
    'El Geneina' => 'Geneina',
    _ => en.isEmpty ? id : en,
  };
}

class DashedPhotoBox extends StatelessWidget {
  const DashedPhotoBox({super.key, required this.label, required this.onTap, this.image});

  final String label;
  final VoidCallback onTap;
  final Widget? image;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Center(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: CustomPaint(
          painter: _DashedPainter(color: primary.withValues(alpha: 0.45)),
          child: SizedBox(
            width: 150,
            height: 150,
            child: image ??
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.photo_camera_outlined, color: primary, size: 36),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(label, textAlign: TextAlign.center, style: TextStyle(color: primary, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
          ),
        ),
      ),
    );
  }
}

class _DashedPainter extends CustomPainter {
  _DashedPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(18));
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = distance + 7;
        canvas.drawPath(metric.extractPath(distance, next.clamp(0, metric.length)), paint);
        distance = next + 5;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedPainter oldDelegate) => oldDelegate.color != color;
}

class VitalTile extends StatelessWidget {
  const VitalTile({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    required this.tint,
    this.child,
  });

  final String label;
  final String value;
  final Color color;
  final Color tint;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(14)),
        child: Column(
          children: [
            Text(label, textAlign: TextAlign.center, maxLines: 2, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
            const SizedBox(height: 4),
            child ?? Text(value, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 14)),
          ],
        ),
      ),
    );
  }
}

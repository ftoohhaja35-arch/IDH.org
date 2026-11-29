import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_chrome.dart';
import '../widgets/hope_widgets.dart';

class NutritionScreen extends StatefulWidget {
  const NutritionScreen({super.key});

  @override
  State<NutritionScreen> createState() => _NutritionScreenState();
}

class _NutritionScreenState extends State<NutritionScreen> {
  String? _visitId;
  final _muac = TextEditingController();
  final _weight = TextEditingController();
  final _height = TextEditingController();
  bool _oedema = false;

  @override
  void dispose() {
    _muac.dispose();
    _weight.dispose();
    _height.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final children = app.scopedVisits.where((visit) {
      final patient = app.patientById(visit.patientId);
      return patient?.isUnderFive ?? false;
    }).toList()
      ..sort((a, b) => b.visitDate.compareTo(a.visitDate));
    return ModuleFrame(
      titleEn: 'Nutrition',
      titleAr: 'التغذية',
      child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if ((app.bannerEn ?? '').isNotEmpty) HopeBanner(text: bannerText(app), onClose: app.clearBanner),
        SectionTitle(app.tr('Measure a child', 'قياس طفل')),
        DropdownButtonFormField<String>(
          initialValue: _visitId,
          decoration: InputDecoration(labelText: app.tr('Visit', 'الزيارة')),
          items: [
            for (final visit in children.take(40))
              DropdownMenuItem(
                value: visit.id,
                child: Text('${app.patientById(visit.patientId)?.displayName(app.arabic) ?? visit.id} · ${visit.visitDate}'),
              ),
          ],
          onChanged: (value) => setState(() => _visitId = value),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: TextField(controller: _muac, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'MUAC cm'))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: _weight, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: app.tr('Weight', 'الوزن')))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: _height, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: app.tr('Height', 'الطول')))),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(app.tr('Nutritional oedema', 'وذمة غذائية')),
          value: _oedema,
          onChanged: (value) => setState(() => _oedema = value),
        ),
        FilledButton(
          onPressed: _visitId == null
              ? null
              : () => app.saveNutrition(
                    visitId: _visitId!,
                    muac: double.tryParse(_muac.text),
                    weight: double.tryParse(_weight.text),
                    height: double.tryParse(_height.text),
                    oedema: _oedema,
                  ),
          child: Text(app.tr('Calculate and save', 'احسب واحفظ')),
        ),
        SectionTitle(app.tr('Children seen', 'الأطفال')),
        for (final row in app.nutrition.where((item) {
          final visit = item.visitId == null ? null : app.visitById(item.visitId!);
          if (visit == null) return false;
          return app.allSites || visit.site == app.workingSite;
        }))
          _NutritionTile(id: row.id),
      ],
    ),
    );
  }
}

class _NutritionTile extends StatelessWidget {
  const _NutritionTile({required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final row = app.nutrition.where((item) => item.id == id).firstOrNull;
    if (row == null) return const SizedBox.shrink();
    final visit = row.visitId == null ? null : app.visitById(row.visitId!);
    final patient = visit == null ? null : app.patientById(visit.patientId);
    final color = switch (row.status) {
      'SAM' => HopeColors.red,
      'MAM' => HopeColors.yellow,
      'Normal' => HopeColors.green,
      _ => HopeColors.muted,
    };
    final status = switch (row.status) {
      'SAM' => app.tr('SAM', 'سوء تغذية شديد'),
      'MAM' => app.tr('MAM', 'سوء تغذية متوسط'),
      'Normal' => app.tr('Normal', 'طبيعي'),
      _ => app.tr('Not classified', 'غير محسوب'),
    };
    final flag = row.needsInpatient
        ? app.tr('Stabilisation centre', 'مركز استقرار')
        : row.referToOtp
            ? 'OTP'
            : row.referToSfp
                ? 'SFP'
                : '';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(patient?.displayName(app.arabic) ?? row.visitId ?? ''),
      subtitle: Text('MUAC ${row.muac ?? '—'} · WHZ ${row.whz?.toStringAsFixed(1) ?? '—'} · $flag'),
      trailing: Text(status, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
    );
  }
}

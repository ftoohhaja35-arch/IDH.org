import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../algorithms/pharmacy_forecast.dart';
import '../clinical/catalog.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_chrome.dart';
import '../widgets/hope_widgets.dart';

class PharmacyScreen extends StatelessWidget {
  const PharmacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final forecasts = app.stockForecasts();
    return ModuleFrame(
      titleEn: 'Pharmacy',
      titleAr: 'الصيدلية',
      child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if ((app.bannerEn ?? '').isNotEmpty) HopeBanner(text: bannerText(app), onClose: app.clearBanner),
        SectionTitle(app.tr('To dispense', 'بانتظار الصرف')),
        if (app.pendingDispenses.isEmpty) Text(app.tr('Nothing waiting.', 'لا توجد وصفات معلقة.')),
        for (final row in app.pendingDispenses)
          _DispenseCard(visitId: row.visit.id, drugId: row.line.drugId, drugName: row.line.drugName, quantity: row.line.quantity, dose: row.line.dose),
        SectionTitle(app.tr('Stock and forecast', 'المخزون والتوقع')),
        for (final item in forecasts) _StockTile(item: item),
      ],
    ),
    );
  }
}

class _DispenseCard extends StatelessWidget {
  const _DispenseCard({
    required this.visitId,
    required this.drugId,
    required this.drugName,
    required this.quantity,
    required this.dose,
  });

  final String visitId;
  final String drugId;
  final String drugName;
  final int quantity;
  final String dose;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final visit = app.visitById(visitId);
    final patient = visit == null ? null : app.patientById(visit.patientId);
    StockForecast? forecast;
    for (final item in app.stockForecasts()) {
      if (item.id == drugId) forecast = item;
    }
    final available = forecast?.available ?? 0;
    final blocked = available <= 0 || quantity > available;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(patient?.displayName(app.arabic) ?? visitId, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(drugLabel(drugName, app.arabic)),
            Text('${app.tr('Requested', 'المطلوب')}: $quantity · ${app.tr('Available', 'المتوفر')}: $available'),
            if (dose.isNotEmpty) Text(dose, style: const TextStyle(color: HopeColors.muted)),
            if (available <= 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(app.tr('Stock is zero. Cannot dispense.', 'الكمية صفر. لا يمكن الصرف.'), style: const TextStyle(color: HopeColors.red, fontWeight: FontWeight.w800)),
              )
            else if (quantity > available)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(app.tr('Not enough stock for this quantity.', 'الكمية المتوفرة أقل من المطلوب.'), style: const TextStyle(color: HopeColors.red, fontWeight: FontWeight.w800)),
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: blocked
                  ? null
                  : () async {
                      final code = await app.dispense(visitId, drugId);
                      if (code != null && context.mounted) {
                        showHopeMessage(
                          context,
                          code == 'stockout'
                              ? app.tr('Stock is zero.', 'المخزون صفر.')
                              : app.tr('Not enough stock.', 'الكمية غير كافية.'),
                        );
                      }
                    },
              child: Text(app.tr('Dispense', 'صرف الدواء')),
            ),
          ],
        ),
      ),
    );
  }
}

class _StockTile extends StatelessWidget {
  const _StockTile({required this.item});
  final StockForecast item;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final color = item.stockout || item.expired
        ? HopeColors.red
        : item.needsAttention
            ? HopeColors.yellow
            : HopeColors.green;
    final days = item.daysRemaining == null ? app.tr('no recent use', 'لا صرف حديث') : '${item.daysRemaining!.toStringAsFixed(0)} ${app.tr('days', 'يوم')}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.circle, color: color, size: 14),
      title: Text(drugLabel(item.drugName, app.arabic)),
      subtitle: Text('${app.tr('Available', 'المتوفر')} ${item.available} · $days${item.expiry == null ? '' : ' · ${item.expiry!.toIso8601String().substring(0, 10)}'}'),
    );
  }
}

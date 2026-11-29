import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../clinical/catalog.dart';
import '../state/app_controller.dart';
import '../widgets/hope_widgets.dart';

class LabScreen extends StatefulWidget {
  const LabScreen({super.key});

  @override
  State<LabScreen> createState() => _LabScreenState();
}

class _LabScreenState extends State<LabScreen> {
  final Map<String, TextEditingController> _controllers = {};

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _controller(String key) => _controllers.putIfAbsent(key, TextEditingController.new);

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final rows = app.pendingLabs;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if ((app.bannerEn ?? '').isNotEmpty) HopeBanner(text: bannerText(app), onClose: app.clearBanner),
        SectionTitle(app.tr('Requested tests', 'الفحوصات المطلوبة')),
        if (rows.isEmpty) Text(app.tr('No pending tests.', 'لا توجد فحوصات معلقة.')),
        for (final row in rows)
          _LabCard(
            visitId: row.visit.id,
            testType: row.request.testType,
            controller: _controller('${row.visit.id}|${row.request.testType}'),
          ),
      ],
    );
  }
}

class _LabCard extends StatefulWidget {
  const _LabCard({required this.visitId, required this.testType, required this.controller});
  final String visitId;
  final String testType;
  final TextEditingController controller;

  @override
  State<_LabCard> createState() => _LabCardState();
}

class _LabCardState extends State<_LabCard> {
  String _qual = 'Negative';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final visit = app.visitById(widget.visitId);
    final patient = visit == null ? null : app.patientById(visit.patientId);
    final test = kLabTests.firstWhere((item) => item.id == widget.testType, orElse: () => kLabTests.first);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(patient?.displayName(app.arabic) ?? widget.visitId, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('${patient?.ageLabel(app.arabic) ?? ''} · ${app.arabic ? test.ar : test.en}'),
            const SizedBox(height: 8),
            if (test.qualitative)
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(label: Text(app.tr('Positive', 'موجب')), selected: _qual == 'Positive', onSelected: (_) => setState(() => _qual = 'Positive')),
                  ChoiceChip(label: Text(app.tr('Negative', 'سالب')), selected: _qual == 'Negative', onSelected: (_) => setState(() => _qual = 'Negative')),
                ],
              )
            else
              TextField(
                controller: widget.controller,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: '${app.tr('Result', 'النتيجة')} (${test.unit})'),
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                final result = test.qualitative ? _qual : widget.controller.text.trim();
                final ok = await app.saveLab(visitId: widget.visitId, testType: widget.testType, result: result, unit: test.unit);
                if (ok) widget.controller.clear();
              },
              child: Text(app.tr('Save result', 'حفظ النتيجة')),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../services/pdf_report.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_widgets.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameAr = TextEditingController();
  final _nameEn = TextEditingController();
  final _age = TextEditingController();
  final _months = TextEditingController();
  final _phone = TextEditingController();
  final _temp = TextEditingController();
  final _bp = TextEditingController();
  final _weight = TextEditingController();
  final _height = TextEditingController();
  final _muac = TextEditingController();
  final _search = TextEditingController();
  String _gender = 'Female';
  String? _camp;
  String? _photo;
  String _query = '';

  @override
  void dispose() {
    for (final c in [_nameAr, _nameEn, _age, _months, _phone, _temp, _bp, _weight, _height, _muac, _search]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final site = app.workingSite == 'All' ? 'Tawila' : app.workingSite;
    final camps = app.campsFor(site);
    _camp ??= camps.first;
    final found = app.search(_query);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if ((app.bannerEn ?? '').isNotEmpty) HopeBanner(text: bannerText(app), onClose: app.clearBanner),
        SectionTitle(app.tr('Find a patient', 'بحث عن مريض')),
        TextField(
          controller: _search,
          onChanged: (value) => setState(() => _query = value),
          decoration: InputDecoration(
            hintText: app.tr('Name, ID or QR', 'الاسم أو الرقم أو QR'),
            prefixIcon: const Icon(Icons.search),
          ),
        ),
        if (_query.trim().isNotEmpty)
          ...found.take(8).map(
                (patient) => ListTile(
                  title: Text(patient.displayName(app.arabic)),
                  subtitle: Text('${patient.id} · ${patient.ageLabel(app.arabic)}'),
                  onTap: () => _showCard(context, app, patient.id),
                ),
              ),
        const SizedBox(height: 8),
        SectionTitle(app.tr('New patient — under a minute', 'مريض جديد — أقل من دقيقة')),
        TextField(controller: _nameAr, decoration: InputDecoration(labelText: app.tr('Name in Arabic', 'الاسم بالعربية'))),
        const SizedBox(height: 8),
        TextField(controller: _nameEn, decoration: InputDecoration(labelText: app.tr('Name in English', 'الاسم بالإنجليزية'))),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: TextField(controller: _age, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: app.tr('Age (years)', 'العمر (سنوات)')))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: _months, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: app.tr('Or months', 'أو بالأشهر')))),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(label: Text(app.tr('Female', 'أنثى')), selected: _gender == 'Female', onSelected: (_) => setState(() => _gender = 'Female')),
            ChoiceChip(label: Text(app.tr('Male', 'ذكر')), selected: _gender == 'Male', onSelected: (_) => setState(() => _gender = 'Male')),
          ],
        ),
        const SizedBox(height: 8),
        TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: app.tr('Phone', 'الهاتف'))),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _camp,
          decoration: InputDecoration(labelText: app.tr('Camp', 'المعسكر')),
          items: [for (final camp in camps) DropdownMenuItem(value: camp, child: Text(camp))],
          onChanged: (value) => setState(() => _camp = value),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => _pick(ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(app.tr('Camera', 'كاميرا')),
            ),
            OutlinedButton.icon(
              onPressed: () => _pick(ImageSource.gallery),
              icon: const Icon(Icons.photo_outlined),
              label: Text(app.tr('Photo', 'صورة')),
            ),
            if (_photo != null) const Icon(Icons.check_circle, color: HopeColors.green),
          ],
        ),
        const SizedBox(height: 12),
        SectionTitle(app.tr('Vitals', 'العلامات الحيوية')),
        Row(
          children: [
            Expanded(child: TextField(controller: _temp, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: app.tr('Temp °C', 'الحرارة')))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: _bp, decoration: InputDecoration(labelText: app.tr('BP', 'الضغط')))),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: TextField(controller: _weight, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: app.tr('Weight kg', 'الوزن كجم')))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: _height, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: app.tr('Height cm', 'الطول سم')))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: _muac, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'MUAC'))),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => _save(app, site),
            icon: const Icon(Icons.qr_code_2),
            label: Text(app.tr('Save and generate QR', 'حفظ وتوليد QR')),
          ),
        ),
      ],
    );
  }

  Future<void> _save(AppController app, String site) async {
    final age = int.tryParse(_age.text.trim());
    final months = int.tryParse(_months.text.trim());
    if (_nameAr.text.trim().length < 2 && _nameEn.text.trim().length < 2) {
      showHopeMessage(context, app.tr('Enter the patient name.', 'اكتب اسم المريض.'));
      return;
    }
    if (age == null && months == null) {
      showHopeMessage(context, app.tr('Enter age in years or months.', 'اكتب العمر بالسنوات أو الأشهر.'));
      return;
    }
    final patient = await app.register({
      'nameAr': _nameAr.text,
      'nameEn': _nameEn.text,
      'gender': _gender,
      'site': site,
      'age': age,
      'ageMonths': months,
      'phone': _phone.text,
      'camp': _camp,
      'photo': _photo,
      'temperature': double.tryParse(_temp.text),
      'bloodPressure': _bp.text,
      'weight': double.tryParse(_weight.text),
      'height': double.tryParse(_height.text),
      'muac': double.tryParse(_muac.text),
    });
    if (patient != null && mounted) {
      _nameAr.clear();
      _nameEn.clear();
      _age.clear();
      _months.clear();
      _phone.clear();
      _temp.clear();
      _bp.clear();
      _weight.clear();
      _height.clear();
      _muac.clear();
      setState(() => _photo = null);
      await _showCard(context, app, patient.id);
    }
  }

  Future<void> _showCard(BuildContext context, AppController app, String id) async {
    final patient = app.patientById(id);
    if (patient == null) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        content: SizedBox(
          width: 520,
          child: PatientQrCard(
            name: patient.fullName,
            nameEn: patient.fullNameEn,
            id: patient.id,
            meta: '${patient.ageLabel(app.arabic)} · ${patient.gender ?? ''} · ${patient.location ?? ''}',
            payload: patient.qrCode,
            logoBytes: app.customLogoBytes,
            accent: app.brandPrimary,
            orgName: app.brandName,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final logo = app.reportLogoBytes;
              if (logo == null) return;
              final org = app.brandingOrganization;
              final bytes = await buildPatientCardPdf(
                logoBytes: logo,
                data: PatientCardData(
                  id: patient.id,
                  name: patient.fullName,
                  nameEn: patient.fullNameEn,
                  ageLabel: patient.ageLabel(false),
                  gender: patient.gender ?? '',
                  site: patient.location ?? '',
                  qrPayload: patient.qrCode,
                  orgName: org.name(false),
                  primaryHex: org.primaryColor,
                  showHopeCobrand: org.showHopeCobrand,
                ),
              );
              await Printing.layoutPdf(onLayout: (_) async => bytes, name: '${patient.id}.pdf');
            },
            child: Text(app.tr('Print card', 'طباعة الكرت')),
          ),
          FilledButton(onPressed: () => Navigator.pop(context), child: Text(app.tr('Close', 'إغلاق'))),
        ],
      ),
    );
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(source: source, maxWidth: 900, imageQuality: 60);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 450000) {
        if (mounted) showHopeMessage(context, 'Photo is too large.');
        return;
      }
      setState(() => _photo = 'data:image/jpeg;base64,${base64Encode(bytes)}');
    } catch (_) {
      if (mounted) {
        final app = context.read<AppController>();
        showHopeMessage(context, app.tr('Camera is not available on this device.', 'الكاميرا غير متاحة على هذا الجهاز.'));
      }
    }
  }
}

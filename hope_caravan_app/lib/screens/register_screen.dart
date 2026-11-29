import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../services/pdf_report.dart';
import '../state/app_controller.dart';
import '../widgets/hope_chrome.dart';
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
  final _hr = TextEditingController();
  final _spo2 = TextEditingController();
  final _search = TextEditingController();
  String _gender = 'Female';
  String? _camp;
  String? _photo;
  String _query = '';
  String? _savedId;
  bool _dirty = true;

  @override
  void dispose() {
    for (final c in [_nameAr, _nameEn, _age, _months, _phone, _temp, _bp, _weight, _height, _muac, _hr, _spo2, _search]) {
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
    return ModuleFrame(
      titleEn: 'Patient Registration',
      titleAr: 'تسجيل مريض',
      onBack: () => app.openSection('dashboard'),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if ((app.bannerEn ?? '').isNotEmpty) HopeBanner(text: bannerText(app), onClose: app.clearBanner),
          DashedPhotoBox(
            label: app.tr('Add Photo / إضافة صورة', 'إضافة صورة / Add Photo'),
            onTap: () => _pickSheet(context),
            image: _photoBytes() == null
                ? null
                : ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.memory(_photoBytes()!, fit: BoxFit.cover, width: 150, height: 150),
                  ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameAr,
            onChanged: (_) => _markDirty(),
            decoration: InputDecoration(labelText: app.tr('Name / الاسم', 'الاسم / Name')),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _nameEn,
            onChanged: (_) => _markDirty(),
            decoration: InputDecoration(labelText: app.tr('Name in English / الاسم بالإنجليزية', 'الاسم بالإنجليزية')),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _age,
                  onChanged: (_) => _markDirty(),
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: app.tr('Age / العمر', 'العمر / Age')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _months,
                  onChanged: (_) => _markDirty(),
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: app.tr('Or months / أو بالأشهر', 'أو بالأشهر')),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _gender,
            decoration: InputDecoration(labelText: app.tr('Gender / الجنس', 'الجنس / Gender')),
            items: [
              DropdownMenuItem(value: 'Male', child: Text(app.tr('Male / ذكر', 'ذكر'))),
              DropdownMenuItem(value: 'Female', child: Text(app.tr('Female / أنثى', 'أنثى'))),
            ],
            onChanged: (value) => setState(() {
              _gender = value ?? 'Female';
              _dirty = true;
            }),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _phone,
            onChanged: (_) => _markDirty(),
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: app.tr('Phone / الهاتف', 'الهاتف'), hintText: '+249'),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _camp,
            decoration: InputDecoration(labelText: app.tr('Location / الموقع', 'الموقع / Location')),
            items: [for (final camp in camps) DropdownMenuItem(value: camp, child: Text('$camp, $site'))],
            onChanged: (value) => setState(() {
              _camp = value;
              _dirty = true;
            }),
          ),
          const SizedBox(height: 12),
          SectionTitle(app.tr('Triage / الفرز', 'الفرز')),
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
              Expanded(child: TextField(controller: _hr, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: app.tr('HR bpm', 'النبض')))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _spo2, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: app.tr('SpO2 %', 'الأكسجين')))),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: TextField(controller: _weight, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: app.tr('Weight kg', 'الوزن كجم')))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _height, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: app.tr('Height cm', 'الطول سم')))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _muac, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'MUAC'))),
            ],
          ),
          const SizedBox(height: 16),
          HopePillButton(
            label: app.tr('Generate QR Code / إنشاء رمز +', 'إنشاء رمز +'),
            color: Theme.of(context).colorScheme.secondary,
            icon: Icons.qr_code_2,
            onPressed: () => _save(app, site, showCard: true),
          ),
          const SizedBox(height: 10),
          HopePillButton(
            label: app.tr('Register Patient / تسجيل المريض +', 'تسجيل المريض +'),
            color: Theme.of(context).colorScheme.primary,
            icon: Icons.person_add_alt_1,
            onPressed: () => _save(app, site, showCard: false),
          ),
          const SizedBox(height: 16),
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
        ],
      ),
    );
  }

  void _markDirty() {
    _dirty = true;
    _savedId = null;
  }

  Future<void> _pickSheet(BuildContext context) async {
    final app = context.read<AppController>();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.photo_camera_outlined), title: Text(app.tr('Camera', 'كاميرا')), onTap: () => Navigator.pop(context, ImageSource.camera)),
            ListTile(leading: const Icon(Icons.photo_outlined), title: Text(app.tr('Photo', 'صورة')), onTap: () => Navigator.pop(context, ImageSource.gallery)),
          ],
        ),
      ),
    );
    if (source != null) await _pick(source);
  }

  Uint8List? _photoBytes() {
    final raw = _photo;
    if (raw == null || !raw.contains(',')) return null;
    try {
      return base64Decode(raw.substring(raw.indexOf(',') + 1));
    } catch (_) {
      return null;
    }
  }

  Future<void> _save(AppController app, String site, {required bool showCard}) async {
    if (!showCard && _savedId != null && !_dirty) {
      showHopeMessage(context, app.tr('Patient already registered.', 'تم تسجيل المريض.'));
      return;
    }
    if (showCard && _savedId != null && !_dirty) {
      await _showCard(context, app, _savedId!);
      return;
    }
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
      'heartRate': int.tryParse(_hr.text),
      'spo2': int.tryParse(_spo2.text),
    });
    if (patient != null && mounted) {
      _savedId = patient.id;
      _dirty = false;
      if (showCard) {
        await _showCard(context, app, patient.id);
      } else {
        showHopeMessage(context, app.tr('Patient ${patient.id} registered.', 'تم تسجيل المريض ${patient.id}.'));
      }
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
      _hr.clear();
      _spo2.clear();
      setState(() => _photo = null);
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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/settings.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';
import '../widgets/hope_chrome.dart';
import '../widgets/hope_widgets.dart';

class FinanceScreen extends StatelessWidget {
  const FinanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ModuleFrame(
      titleEn: 'Finance & Budget',
      titleAr: 'المالية والميزانية',
      child: FinancePanel(readOnly: true),
    );
  }
}

class FinancePanel extends StatefulWidget {
  const FinancePanel({super.key, required this.readOnly});

  final bool readOnly;

  @override
  State<FinancePanel> createState() => _FinancePanelState();
}

class _FinancePanelState extends State<FinancePanel> {
  final _grant = TextEditingController();
  final _donor = TextEditingController();
  final _allocated = TextEditingController();
  final _officer = TextEditingController();
  final _bank = TextEditingController();
  String _currency = 'USD';
  var _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    final settings = context.read<AppController>().settings;
    _grant.text = settings.grantCode ?? '';
    _donor.text = settings.primaryDonor ?? '';
    _allocated.text = settings.totalAllocatedBudget == 0 ? '' : settings.totalAllocatedBudget.toString();
    _officer.text = settings.financialOfficer ?? '';
    _bank.text = settings.bankDetails ?? '';
    _currency = settings.currency;
    _ready = true;
  }

  @override
  void dispose() {
    _grant.dispose();
    _donor.dispose();
    _allocated.dispose();
    _officer.dispose();
    _bank.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final allocated = double.tryParse(_allocated.text.trim()) ?? app.settings.totalAllocatedBudget;
    final rows = _rowsFor(app);
    final summary = summarizeFinances(allocated: allocated < 0 ? 0 : allocated, currency: _currency, records: rows);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          app.tr('Financial profile', 'الملف المالي'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (widget.readOnly) ...[
          _line(app.tr('Currency', 'العملة'), app.settings.currency),
          _line(app.tr('Grant / project code', 'رمز المنحة / المشروع'), app.settings.grantCode ?? '—'),
          _line(app.tr('Primary donor', 'الممول الرئيسي'), app.settings.primaryDonor ?? '—'),
          _line(app.tr('Total allocated budget', 'إجمالي الميزانية المخصصة'), app.settings.totalAllocatedBudget.toStringAsFixed(2)),
          _line(app.tr('Financial officer', 'المسؤول المالي'), app.settings.financialOfficer ?? '—'),
          _line(app.tr('Bank / IBAN / transfer', 'البنك / الآيبان / التحويل'), app.settings.bankDetails ?? '—'),
          if (app.can('settings'))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => app.openSettings(tab: 1),
                icon: const Icon(Icons.edit_outlined),
                label: Text(app.tr('Edit in system settings', 'التعديل من إعدادات النظام')),
              ),
            ),
        ] else ...[
          DropdownButtonFormField<String>(
            initialValue: _currency,
            decoration: InputDecoration(labelText: app.tr('Currency', 'العملة')),
            items: [for (final code in kCurrencies) DropdownMenuItem(value: code, child: Text(code))],
            onChanged: (value) => setState(() => _currency = value ?? 'USD'),
          ),
          const SizedBox(height: 8),
          TextField(controller: _grant, decoration: InputDecoration(labelText: app.tr('Grant / project code', 'رمز المنحة / المشروع'))),
          const SizedBox(height: 8),
          TextField(controller: _donor, decoration: InputDecoration(labelText: app.tr('Primary donor', 'الممول الرئيسي'))),
          const SizedBox(height: 8),
          TextField(
            controller: _allocated,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: app.tr('Total allocated budget', 'إجمالي الميزانية المخصصة')),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          TextField(controller: _officer, decoration: InputDecoration(labelText: app.tr('Financial officer contact', 'بيانات المسؤول المالي'))),
          const SizedBox(height: 8),
          TextField(
            controller: _bank,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(labelText: app.tr('Bank / IBAN / transfer details', 'تفاصيل البنك أو الآيبان أو التحويل')),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              onPressed: () => _saveProfile(app),
              child: Text(app.tr('Save financial profile', 'حفظ الملف المالي')),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(app.tr('Live summary', 'ملخص مباشر'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _stat(app.tr('Allocated', 'المخصص'), summary.allocated, summary.currency, HopeColors.blue),
            _stat(app.tr('Grants received', 'المنح المستلمة'), summary.grantsReceived, summary.currency, HopeColors.green),
            _stat(app.tr('Spent', 'المصروف'), summary.spent, summary.currency, HopeColors.red),
            _stat(app.tr('Remaining', 'المتبقي'), summary.remaining, summary.currency, HopeColors.blueDark),
            _stat(app.tr('Burn rate %', 'نسبة الصرف %'), summary.burnRatePercent, '%', HopeColors.gold, percent: true),
          ],
        ),
        if (summary.expenseByCategory.isNotEmpty) ...[
          const SizedBox(height: 8),
          HopeBars(
            rows: summary.expenseByCategory.entries
                .map((entry) => (financeCategoryLabel(entry.key, app.arabic), entry.value.round()))
                .toList()
              ..sort((a, b) => b.$2.compareTo(a.$2)),
            color: HopeColors.green,
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: Text(app.tr('Ledger', 'سجل القيود'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            if (!widget.readOnly)
              FilledButton.icon(
                onPressed: () => _edit(context, app, null),
                icon: const Icon(Icons.add),
                label: Text(app.tr('Add', 'إضافة')),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty) Text(app.tr('No financial records yet.', 'لا توجد قيود مالية بعد.')),
        for (final row in rows) _ledgerTile(context, app, row),
      ],
    );
  }

  List<FinancialRecord> _rowsFor(AppController app) {
    final rows = [...app.financialRecords];
    if (widget.readOnly && !app.allSites) {
      rows.retainWhere((row) => row.site == null || row.site!.isEmpty || row.site == app.workingSite);
    }
    rows.sort((a, b) => b.recordDate.compareTo(a.recordDate));
    return rows;
  }

  Widget _line(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text.rich(TextSpan(children: [
        TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w800)),
        TextSpan(text: value),
      ])),
    );
  }

  Widget _stat(String label, double value, String unit, Color color, {bool percent = false}) {
    final shown = percent ? value.toStringAsFixed(1) : value.toStringAsFixed(0);
    return SizedBox(
      width: 160,
      child: KpiCard(label: label, value: percent ? shown : '$shown $unit', icon: Icons.payments_outlined, color: color),
    );
  }

  Widget _ledgerTile(BuildContext context, AppController app, FinancialRecord row) {
    final title = '${row.isInflow ? app.tr('Inflow', 'وارد') : app.tr('Expense', 'مصروف')} · ${financeCategoryLabel(row.category, app.arabic)}';
    final org = app.organizationById(row.organizationId);
    final detail = [
      '${row.currency} ${row.amount.toStringAsFixed(2)}',
      row.recordDate,
      if ((row.site ?? '').isNotEmpty) row.site!,
      if (org != null) org.name(app.arabic),
      if ((row.referenceNo ?? '').isNotEmpty) row.referenceNo!,
    ].join(' · ');
    return Card(
      child: ListTile(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(detail),
        trailing: widget.readOnly
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(onPressed: () => _edit(context, app, row), icon: const Icon(Icons.edit_outlined)),
                  IconButton(onPressed: () => _confirmDelete(context, app, row), icon: const Icon(Icons.delete_outline)),
                ],
              ),
      ),
    );
  }

  Future<void> _saveProfile(AppController app) async {
    final amount = _allocated.text.trim().isEmpty ? 0.0 : double.tryParse(_allocated.text.trim());
    if (amount == null || amount < 0) {
      showHopeMessage(context, app.tr('Enter a valid budget.', 'أدخل ميزانية صحيحة.'));
      return;
    }
    final current = app.settings;
    await app.saveSettings(
      current.copyWith(
        currency: _currency,
        grantCode: _grant.text,
        primaryDonor: _donor.text,
        totalAllocatedBudget: amount,
        financialOfficer: _officer.text,
        bankDetails: _bank.text,
        clearGrantCode: _grant.text.trim().isEmpty,
        clearPrimaryDonor: _donor.text.trim().isEmpty,
        clearFinancialOfficer: _officer.text.trim().isEmpty,
        clearBankDetails: _bank.text.trim().isEmpty,
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, AppController app, FinancialRecord row) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(app.tr('Delete this record?', 'حذف هذا القيد؟')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(app.tr('Cancel', 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(app.tr('Delete', 'حذف'))),
        ],
      ),
    );
    if (yes == true) await app.deleteFinancial(row.id);
  }

  Future<void> _edit(BuildContext context, AppController app, FinancialRecord? existing) async {
    final saved = await showDialog<FinancialRecord>(
      context: context,
      builder: (context) => _FinanceEditor(app: app, existing: existing),
    );
    if (saved != null) await app.saveFinancial(saved);
  }
}

class _FinanceEditor extends StatefulWidget {
  const _FinanceEditor({required this.app, required this.existing});

  final AppController app;
  final FinancialRecord? existing;

  @override
  State<_FinanceEditor> createState() => _FinanceEditorState();
}

class _FinanceEditorState extends State<_FinanceEditor> {
  late String _kind;
  late String _category;
  late String _currency;
  late String _site;
  String? _orgId;
  late final TextEditingController _amount;
  late final TextEditingController _date;
  late final TextEditingController _partner;
  late final TextEditingController _reference;
  late final TextEditingController _notes;

  @override
  void initState() {
    super.initState();
    final row = widget.existing;
    _kind = row?.kind ?? 'expense';
    _category = row?.category ?? 'medicines';
    _currency = row?.currency ?? widget.app.settings.currency;
    _site = row?.site ?? (widget.app.workingSite == 'All' ? widget.app.operationalSites.first.id : widget.app.workingSite);
    _orgId = row?.organizationId;
    _amount = TextEditingController(text: row == null ? '' : row.amount.toString());
    _date = TextEditingController(text: row?.recordDate ?? widget.app.today);
    _partner = TextEditingController(text: row?.partnerName ?? '');
    _reference = TextEditingController(text: row?.referenceNo ?? '');
    _notes = TextEditingController(text: row?.notes ?? '');
  }

  @override
  void dispose() {
    _amount.dispose();
    _date.dispose();
    _partner.dispose();
    _reference.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return AlertDialog(
      title: Text(widget.existing == null ? app.tr('New record', 'قيد جديد') : app.tr('Edit record', 'تعديل القيد')),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _kind,
                decoration: InputDecoration(labelText: app.tr('Type', 'النوع')),
                items: [
                  DropdownMenuItem(value: 'inflow', child: Text(app.tr('Funding / grant inflow', 'وارد تمويل / منحة'))),
                  DropdownMenuItem(value: 'expense', child: Text(app.tr('Operational expense', 'مصروف تشغيلي'))),
                ],
                onChanged: (value) => setState(() => _kind = value ?? 'expense'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: InputDecoration(labelText: app.tr('Category', 'التصنيف')),
                items: [
                  for (final item in kFinanceCategories)
                    DropdownMenuItem(value: item.id, child: Text(app.arabic ? item.ar : item.en)),
                ],
                onChanged: (value) => setState(() => _category = value ?? 'other'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: app.tr('Amount', 'المبلغ')),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: InputDecoration(labelText: app.tr('Currency', 'العملة')),
                items: [for (final code in kCurrencies) DropdownMenuItem(value: code, child: Text(code))],
                onChanged: (value) => setState(() => _currency = value ?? 'USD'),
              ),
              const SizedBox(height: 8),
              TextField(controller: _date, decoration: InputDecoration(labelText: app.tr('Date (YYYY-MM-DD)', 'التاريخ'))),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _site,
                decoration: InputDecoration(labelText: app.tr('Site', 'الموقع')),
                items: [
                  for (final site in app.settings.sites) DropdownMenuItem(value: site.id, child: Text(site.label(app.arabic))),
                ],
                onChanged: (value) => setState(() => _site = value ?? _site),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                initialValue: _orgId,
                decoration: InputDecoration(labelText: app.tr('Partner organization', 'المنظمة الشريكة')),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(app.tr('None', 'بدون'))),
                  for (final org in app.organizations) DropdownMenuItem(value: org.id, child: Text(org.name(app.arabic))),
                ],
                onChanged: (value) => setState(() => _orgId = value),
              ),
              const SizedBox(height: 8),
              TextField(controller: _partner, decoration: InputDecoration(labelText: app.tr('Partner name (if not listed)', 'اسم الشريك إن لم يكن بالقائمة'))),
              const SizedBox(height: 8),
              TextField(controller: _reference, decoration: InputDecoration(labelText: app.tr('Reference / receipt number', 'رقم المرجع / الإيصال'))),
              const SizedBox(height: 8),
              TextField(controller: _notes, decoration: InputDecoration(labelText: app.tr('Notes', 'ملاحظات'))),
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

  void _submit() {
    final app = widget.app;
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount < 0) {
      showHopeMessage(context, app.tr('Enter a valid amount.', 'أدخل مبلغاً صحيحاً.'));
      return;
    }
    if (DateTime.tryParse(_date.text.trim()) == null) {
      showHopeMessage(context, app.tr('Use a date like 2026-11-29.', 'استخدم تاريخاً مثل 2026-11-29.'));
      return;
    }
    final current = widget.existing;
    Navigator.pop(
      context,
      FinancialRecord(
        id: current?.id ?? '',
        kind: _kind,
        category: _category,
        amount: amount,
        currency: _currency,
        recordDate: _date.text.trim(),
        site: _site,
        organizationId: _orgId,
        partnerName: _partner.text,
        referenceNo: _reference.text,
        notes: _notes.text,
        createdAt: current?.createdAt,
        updatedAt: null,
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/sync_service.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';

Future<void> showSyncSettingsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) => const SyncSettingsDialog(),
  );
}

class SyncSettingsDialog extends StatefulWidget {
  const SyncSettingsDialog({super.key});

  @override
  State<SyncSettingsDialog> createState() => _SyncSettingsDialogState();
}

class _SyncSettingsDialogState extends State<SyncSettingsDialog> {
  final _url = TextEditingController();
  final _key = TextEditingController();
  var _filled = false;
  var _obscure = true;
  var _probing = false;
  var _syncing = false;
  String? _formError;
  SyncProbe? _probe;
  String? _result;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    final app = context.read<AppController>();
    _url.text = app.supabaseUrl;
    _key.text = app.supabaseAnonKey;
    _filled = true;
  }

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final admin = app.user?.role == 'Admin';
    final pending = app.snapshot?.pendingSync ?? 0;
    final stuck = app.snapshot?.stuckSync ?? 0;
    final result = _result;
    return AlertDialog(
      title: Text(app.tr('Supabase sync', 'مزامنة سوبابيس')),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _statusLine(app),
                key: const Key('sync-status'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                app.supabaseUrl,
                key: const Key('supabase-url'),
                style: const TextStyle(color: HopeColors.muted),
              ),
              const SizedBox(height: 10),
              Text(
                app.tr(
                  '$pending change(s) waiting',
                  '$pending تغيير بانتظار المزامنة',
                ),
              ),
              if (stuck > 0)
                Text(
                  app.tr(
                    '$stuck change(s) stopped after repeated errors',
                    '$stuck تغيير توقف بعد أخطاء متكررة',
                  ),
                  style: const TextStyle(color: HopeColors.red),
                ),
              Text(
                app.tr(
                  'Last sync: ${_stamp(app.lastSyncAt)}',
                  'آخر مزامنة: ${_stamp(app.lastSyncAt)}',
                ),
                key: const Key('last-sync'),
              ),
              if (result != null) ...[const SizedBox(height: 8), Text(result)],
              const SizedBox(height: 12),
              if (admin) ...[
                TextField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: app.tr('Project URL', 'عنوان المشروع'),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _key,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: app.tr('Publishable key', 'المفتاح العام'),
                    isDense: true,
                    suffixIcon: IconButton(
                      tooltip: app.tr('Show key', 'إظهار المفتاح'),
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                if (_formError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _formError!,
                    style: const TextStyle(color: HopeColors.red),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      key: const Key('save-supabase'),
                      onPressed: _syncing || _probing ? null : () => _save(app),
                      child: Text(app.tr('Save', 'حفظ')),
                    ),
                    TextButton(
                      key: const Key('reset-supabase'),
                      onPressed:
                          _syncing || _probing ? null : () => _reset(app),
                      child: Text(
                        app.tr('Use built-in project', 'المشروع المدمج'),
                      ),
                    ),
                  ],
                ),
              ] else
                Text(
                  app.tr(
                    'An admin can change the project URL and key. Key ${_mask(app.supabaseAnonKey)}.',
                    'المدير فقط يغيّر العنوان والمفتاح. المفتاح ${_mask(app.supabaseAnonKey)}.',
                  ),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    key: const Key('test-connection'),
                    onPressed: _probing || _syncing ? null : _test,
                    child: Text(
                      _probing
                          ? app.tr('Testing…', 'جارٍ الاختبار…')
                          : app.tr('Test connection', 'اختبار الاتصال'),
                    ),
                  ),
                  FilledButton(
                    key: const Key('sync-now'),
                    onPressed: _probing || _syncing || app.busy ? null : _sync,
                    child: Text(
                      _syncing
                          ? app.tr('Syncing…', 'جارٍ المزامنة…')
                          : app.tr('Sync now', 'مزامنة الآن'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(app.tr('Close', 'إغلاق')),
        ),
      ],
    );
  }

  String _statusLine(AppController app) {
    if (!app.supabaseConfigured) return app.tr('Not configured', 'غير مُعد');
    final where = app.supabaseUsingOverride
        ? app.tr('custom project', 'مشروع مخصص')
        : app.tr('built-in project', 'المشروع المدمج');
    final probe = _probe;
    if (_probing) {
      return app.tr('Checking the connection…', 'جارٍ فحص الاتصال…');
    }
    if (probe == null) {
      return switch (app.syncState) {
        'ok' => app.tr(
            'Last sync succeeded · $where',
            'نجحت آخر مزامنة · $where',
          ),
        'offline' => app.tr(
            'Offline · changes stay on this phone · $where',
            'بدون اتصال · التغييرات على الجهاز · $where',
          ),
        'error' => app.tr(
            'Last sync had errors · $where',
            'آخر مزامنة فيها أخطاء · $where',
          ),
        'unconfigured' => app.tr('Not configured', 'غير مُعد'),
        _ => app.tr('Ready · $where', 'جاهز · $where'),
      };
    }
    if (!probe.reachable) {
      return app.tr(
        'No connection. Changes stay on this phone.',
        'لا يوجد اتصال. التغييرات تبقى على هذا الهاتف.',
      );
    }
    if (probe.readable) {
      return app.tr(
        'Connected. A live read succeeded.',
        'متصل. نجحت قراءة مباشرة.',
      );
    }
    return app.tr(
      'The project answered, but the data API returned HTTP ${probe.restCode ?? '—'}.',
      'المشروع رد، لكن واجهة البيانات أعادت HTTP ${probe.restCode ?? '—'}.',
    );
  }

  Future<void> _test() async {
    final app = context.read<AppController>();
    setState(() {
      _probing = true;
      _formError = null;
    });
    final probe = await app.syncService.testConnection();
    if (!mounted) return;
    setState(() {
      _probing = false;
      _probe = probe;
    });
  }

  Future<void> _sync() async {
    final app = context.read<AppController>();
    setState(() => _syncing = true);
    final report = await app.syncNow();
    if (!mounted) return;
    setState(() {
      _syncing = false;
      _result = app.tr(report.messageEn, report.messageAr);
      _probe = null;
    });
  }

  Future<void> _save(AppController app) async {
    final problem = await app.saveSupabaseSettings(
      url: _url.text,
      anonKey: _key.text,
    );
    if (!mounted) return;
    setState(() {
      _formError = problem == null ? null : _problem(app, problem);
      _probe = null;
      if (problem == null) {
        _url.text = app.supabaseUrl;
        _key.text = app.supabaseAnonKey;
        _result = app.tr('Saved.', 'تم الحفظ.');
      }
    });
  }

  Future<void> _reset(AppController app) async {
    await app.resetSupabaseSettings();
    if (!mounted) return;
    setState(() {
      _url.text = app.supabaseUrl;
      _key.text = app.supabaseAnonKey;
      _formError = null;
      _probe = null;
      _result = app.tr(
        'Using the built-in project.',
        'يُستخدم المشروع المدمج.',
      );
    });
  }

  String _problem(AppController app, String code) {
    return switch (code) {
      'url' => app.tr(
          'Enter an https project URL.',
          'أدخل عنوان https للمشروع.',
        ),
      'secret' => app.tr(
          'That is a secret key. Paste the publishable key.',
          'هذا مفتاح سري. الصق المفتاح العام.',
        ),
      'key' => app.tr('Enter the publishable key.', 'أدخل المفتاح العام.'),
      _ => code,
    };
  }
}

String _stamp(DateTime? time) {
  if (time == null) return '—';
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}';
}

String _mask(String key) {
  if (key.length <= 8) return '••••';
  return '${key.substring(0, 4)}…${key.substring(key.length - 4)}';
}

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../state/app_controller.dart';
import '../theme/hope_theme.dart';

class BackupActions extends StatelessWidget {
  const BackupActions({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(app.tr('Backup & restore', 'النسخ الاحتياطي والاستعادة'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
          app.tr(
            'Export keeps a copy of the register on this phone and lets you share it. Restore merges the file into the register and does not delete records that are only on this device.',
            'التصدير يحفظ نسخة من السجل على هذا الجهاز ويمكن مشاركته. الاستعادة تدمج الملف في السجل ولا تحذف السجلات الموجودة على الجهاز فقط.',
          ),
          style: const TextStyle(color: HopeColors.muted),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('backup-export'),
          onPressed: () => exportHopeBackup(context),
          icon: const Icon(Icons.ios_share),
          label: Text(app.tr('Export backup', 'تصدير نسخة')),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('backup-restore'),
          onPressed: () => restoreHopeBackup(context),
          icon: const Icon(Icons.settings_backup_restore),
          label: Text(app.tr('Restore backup', 'استعادة نسخة')),
        ),
      ],
    );
  }
}

Future<void> exportHopeBackup(BuildContext context) async {
  final app = context.read<AppController>();
  final map = await app.exportBackup();
  final dir = await getApplicationDocumentsDirectory();
  final folder = Directory(p.join(dir.path, 'backups'));
  await folder.create(recursive: true);
  final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
  final file = File(p.join(folder.path, 'hope-backup-$stamp.json'));
  await file.writeAsString(const JsonEncoder.withIndent('  ').convert(map));
  if (!context.mounted) return;
  await Share.shareXFiles(
    [XFile(file.path)],
    subject: app.tr('HOPE Caravan backup', 'نسخة قافلة الأمل'),
  );
}

Future<void> restoreHopeBackup(BuildContext context) async {
  final app = context.read<AppController>();
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(app.tr('Restore backup', 'استعادة نسخة')),
      content: Text(
        app.tr(
          'Records in the file are merged in. Records that exist only on this phone are kept.',
          'تُدمج سجلات الملف. السجلات الموجودة على هذا الهاتف فقط تبقى.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(app.tr('Cancel', 'إلغاء'))),
        FilledButton(
          key: const Key('confirm-restore'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(app.tr('Restore', 'استعادة')),
        ),
      ],
    ),
  );
  if (yes != true || !context.mounted) return;
  final picked = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['json'],
  );
  final path = picked?.files.single.path;
  if (path == null || !context.mounted) return;
  try {
    final decoded = jsonDecode(await File(path).readAsString());
    if (decoded is! Map) throw const FormatException('backup');
    await app.mergeBackup(decoded.map((key, value) => MapEntry(key.toString(), value)));
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
  }
}

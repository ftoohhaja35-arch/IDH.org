import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../algorithms/triage_algorithm.dart';
import '../state/app_controller.dart';
import '../theme/hope_theme.dart';

class HopeLogo extends StatelessWidget {
  const HopeLogo({super.key, this.height = 72, this.bytes});

  final double height;
  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    if (bytes != null && bytes!.isNotEmpty) {
      return Image.memory(
        bytes!,
        height: height,
        fit: BoxFit.contain,
        gaplessPlayback: true,
      );
    }
    return Image.asset(
      'assets/images/hope-logo.png',
      height: height,
      fit: BoxFit.contain,
    );
  }
}

class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: hopeSurface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: hopeLine(context)),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: color, height: 1)),
                const SizedBox(height: 4),
                Text(label, style: TextStyle(color: hopeMuted(context), fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TriageBadge extends StatelessWidget {
  const TriageBadge({super.key, required this.result, required this.arabic});

  final TriageResult result;
  final bool arabic;

  @override
  Widget build(BuildContext context) {
    final color = switch (result.level) {
      TriageLevel.red => HopeColors.red,
      TriageLevel.yellow => const Color(0xFFB8860B),
      TriageLevel.green => HopeColors.greenDark,
    };
    final bg = switch (result.level) {
      TriageLevel.red => const Color(0xFFFFEBEE),
      TriageLevel.yellow => const Color(0xFFFFF8E1),
      TriageLevel.green => const Color(0xFFE8F5E9),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        arabic ? result.labelAr : result.labelEn,
        style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12),
      ),
    );
  }
}

class HopeBars extends StatelessWidget {
  const HopeBars({super.key, required this.rows, this.color = HopeColors.blue});

  final List<(String, int)> rows;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return Text('—', style: TextStyle(color: HopeColors.muted));
    }
    final maxValue = rows.map((row) => row.$2).fold<int>(1, (a, b) => a > b ? a : b);
    return Column(
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 140,
                  child: Text(row.$1, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: row.$2 / maxValue,
                      minHeight: 12,
                      backgroundColor: HopeColors.blueSoft,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(width: 28, child: Text('${row.$2}', textAlign: TextAlign.end)),
              ],
            ),
          ),
      ],
    );
  }
}

class PatientQrCard extends StatelessWidget {
  const PatientQrCard({
    super.key,
    required this.name,
    required this.nameEn,
    required this.id,
    required this.meta,
    required this.payload,
    this.logoBytes,
    this.accent = HopeColors.blue,
    this.orgName,
  });

  final String name;
  final String nameEn;
  final String id;
  final String meta;
  final String payload;
  final Uint8List? logoBytes;
  final Color accent;
  final String? orgName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent, width: 1.4),
      ),
      child: Row(
        children: [
          HopeLogo(height: 72, bytes: logoBytes),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (orgName != null)
                  Text(orgName!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: accent)),
                Text(name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: accent)),
                Text(nameEn, style: const TextStyle(color: HopeColors.muted)),
                const SizedBox(height: 6),
                Text(id, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(meta, style: const TextStyle(color: HopeColors.muted)),
              ],
            ),
          ),
          QrImageView(
            data: payload,
            size: 104,
            backgroundColor: Colors.white,
          ),
        ],
      ),
    );
  }
}

class HopeBanner extends StatelessWidget {
  const HopeBanner({super.key, required this.text, required this.onClose});

  final String text;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: HopeColors.blueSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: HopeColors.blue, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
          IconButton(onPressed: onClose, icon: const Icon(Icons.close, size: 18)),
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 8),
      child: Text(
        text,
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}

void showHopeMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

String bannerText(AppController app) => app.arabic ? (app.bannerAr ?? '') : (app.bannerEn ?? '');

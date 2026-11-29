/// Lab bench statuses stored on a visit's `lab_requests` JSON.
const String kLabPending = 'pending';
const String kLabInProgress = 'in_progress';
const String kLabDone = 'done';

const String kFlagNormal = 'normal';
const String kFlagAbnormal = 'abnormal';
const String kFlagCritical = 'critical';

/// Pending, in progress, or completed. Unknown values stay on the pending tab.
String labBucket(String status) {
  if (status == kLabDone || status == 'completed') return 'completed';
  if (status == kLabInProgress || status == 'in-progress') return 'in_progress';
  return 'pending';
}

int labFlagRank(String flag) {
  return switch (flag) {
    kFlagCritical => 2,
    kFlagAbnormal => 1,
    _ => 0,
  };
}

class LabNote {
  const LabNote({required this.flag, required this.text});

  final String flag;
  final String text;
}

final _notePattern = RegExp(r'^\[(normal|abnormal|critical)\]\s*([\s\S]*)$');

LabNote decodeLabNote(String? raw) {
  final value = raw?.trim() ?? '';
  final match = _notePattern.firstMatch(value);
  if (match == null) return LabNote(flag: kFlagNormal, text: value);
  return LabNote(flag: match.group(1)!, text: (match.group(2) ?? '').trim());
}

String encodeLabNote(String flag, String text) {
  final clean = text.trim();
  if (flag != kFlagAbnormal && flag != kFlagCritical) return clean;
  return clean.isEmpty ? '[$flag]' : '[$flag] $clean';
}

class HbAlert {
  const HbAlert({required this.flag, required this.messageEn, required this.messageAr, required this.value});

  final String flag;
  final String messageEn;
  final String messageAr;
  final double value;
}

/// Hemoglobin under 11 g/dL is low. Under 7 g/dL is critical.
HbAlert? hemoglobinAlert(String result) {
  final hb = double.tryParse(result.trim().replaceAll(',', '.'));
  if (hb == null) return null;
  if (hb < 7) {
    final shown = hb.toStringAsFixed(1);
    return HbAlert(
      flag: kFlagCritical,
      value: hb,
      messageEn: 'Low hemoglobin $shown g/dL — critical. Tell the requesting doctor now.',
      messageAr: 'هيموغلوبين منخفض $shown جم/دل — حرج. أخبر الطبيب الطالب الآن.',
    );
  }
  if (hb < 11) {
    final shown = hb.toStringAsFixed(1);
    return HbAlert(
      flag: kFlagAbnormal,
      value: hb,
      messageEn: 'Low hemoglobin $shown g/dL.',
      messageAr: 'هيموغلوبين منخفض $shown جم/دل.',
    );
  }
  return null;
}

class VisitVitalsNote {
  const VisitVitalsNote({required this.notes, this.heartRate, this.spo2});

  final String notes;
  final int? heartRate;
  final int? spo2;
}

final _vitalsPattern = RegExp(r'\[\[v1:hr=(\d*);spo2=(\d*)\]\]');

int? _readVital(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  return int.tryParse(raw);
}

VisitVitalsNote splitVitals(String? raw) {
  final value = raw ?? '';
  final match = _vitalsPattern.firstMatch(value);
  if (match == null) {
    return VisitVitalsNote(notes: value.trim());
  }
  final notes = value.replaceFirst(match.group(0)!, '').trim();
  return VisitVitalsNote(
    notes: notes,
    heartRate: _readVital(match.group(1)),
    spo2: _readVital(match.group(2)),
  );
}

String composeVisitNotes(String? clinical, {int? heartRate, int? spo2}) {
  final clean = splitVitals(clinical).notes.trim();
  if (heartRate == null && spo2 == null) return clean;
  final tag = '[[v1:hr=${heartRate ?? ''};spo2=${spo2 ?? ''}]]';
  if (clean.isEmpty) return tag;
  return '$clean\n$tag';
}

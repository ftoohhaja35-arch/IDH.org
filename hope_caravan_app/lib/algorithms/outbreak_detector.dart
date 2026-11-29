/// Daily case counts for one diagnosis at one site.
class DailyDiagnosisCount {
  const DailyDiagnosisCount({
    required this.site,
    required this.diagnosisKey,
    required this.day,
    required this.count,
  });

  final String site;
  final String diagnosisKey;
  final DateTime day;
  final int count;
}

class OutbreakAlert {
  const OutbreakAlert({
    required this.site,
    required this.diagnosisKey,
    required this.recentCases,
    required this.baselineCases,
    required this.ratio,
    required this.severity,
    required this.messageEn,
    required this.messageAr,
  });

  final String site;
  final String diagnosisKey;

  /// Cases in the last 3 days, including today.
  final int recentCases;

  /// Cases expected in 3 days from the previous 14-day daily mean.
  final double baselineCases;
  final double ratio;

  /// `spike` or `watch`.
  final String severity;
  final String messageEn;
  final String messageAr;
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Flags a diagnosis at a site when the last 3 days jump above the recent baseline.
///
/// Baseline is the daily mean of the 14 days before that window, multiplied by 3
/// so it is on the same scale as [OutbreakAlert.recentCases].
///
/// * Spike: at least 5 recent cases and at least twice the baseline
///   (a silent baseline still spikes at 5 cases).
/// * Watch: at least 4 recent cases and at least 1.5× the baseline.
List<OutbreakAlert> detectOutbreaks(
  List<DailyDiagnosisCount> series, {
  DateTime? today,
  int recentDays = 3,
  int baselineDays = 14,
  int caseThreshold = 5,
}) {
  final todayDate = _dateOnly(today ?? DateTime.now());
  final grouped = <String, Map<DateTime, int>>{};
  final labels = <String, (String, String)>{};
  for (final row in series) {
    if (row.count <= 0 || row.diagnosisKey.trim().isEmpty) continue;
    final key = '${row.site}||${row.diagnosisKey}';
    final day = _dateOnly(row.day);
    final byDay = grouped.putIfAbsent(key, () => {});
    byDay[day] = (byDay[day] ?? 0) + row.count;
    labels[key] = (row.site, row.diagnosisKey);
  }

  final alerts = <OutbreakAlert>[];
  grouped.forEach((key, byDay) {
    final site = labels[key]!.$1;
    final diagnosis = labels[key]!.$2;
    var recent = 0;
    for (var i = 0; i < recentDays; i++) {
      recent += byDay[todayDate.subtract(Duration(days: i))] ?? 0;
    }
    var baselineTotal = 0;
    for (var i = recentDays; i < recentDays + baselineDays; i++) {
      baselineTotal += byDay[todayDate.subtract(Duration(days: i))] ?? 0;
    }
    final expected = baselineDays == 0 ? 0.0 : (baselineTotal / baselineDays) * recentDays;
    final ratio = expected <= 0 ? (recent > 0 ? double.infinity : 0.0) : recent / expected;
    final spikeMin = caseThreshold < 1 ? 1 : caseThreshold;
    final watchMin = spikeMin > 1 ? spikeMin - 1 : 1;
    final spike = recent >= spikeMin && (expected <= 0 || recent >= expected * 2);
    final watch = !spike && recent >= watchMin && expected > 0 && recent >= expected * 1.5;
    if (!spike && !watch) return;
    final severity = spike ? 'spike' : 'watch';
    final ratioText = ratio.isFinite ? '${ratio.toStringAsFixed(1)}×' : 'new cluster';
    alerts.add(
      OutbreakAlert(
        site: site,
        diagnosisKey: diagnosis,
        recentCases: recent,
        baselineCases: expected,
        ratio: ratio,
        severity: severity,
        messageEn: '$diagnosis at $site: $recent cases in $recentDays days '
            'versus ${expected.toStringAsFixed(1)} expected ($ratioText).',
        messageAr: '$diagnosis في $site: $recent حالة خلال $recentDays أيام '
            'مقابل ${expected.toStringAsFixed(1)} متوقعة ($ratioText).',
      ),
    );
  });

  alerts.sort((a, b) {
    final sev = (b.severity == 'spike' ? 1 : 0).compareTo(a.severity == 'spike' ? 1 : 0);
    if (sev != 0) return sev;
    return b.recentCases.compareTo(a.recentCases);
  });
  return alerts;
}

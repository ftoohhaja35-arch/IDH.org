import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hope_caravan_app/algorithms/algorithms.dart';

void main() {
  group('MUAC classification', () {
    test('boundaries match the caravan cut-offs', () {
      expect(classifyMuac(11.0), NutritionClass.sam);
      expect(classifyMuac(11.49), NutritionClass.sam);
      expect(classifyMuac(11.5), NutritionClass.mam);
      expect(classifyMuac(12.4), NutritionClass.mam);
      expect(classifyMuac(12.49), NutritionClass.mam);
      expect(classifyMuac(12.5), NutritionClass.normal);
      expect(classifyMuac(13.5), NutritionClass.normal);
    });

    test('a millimetre entry is converted before classification', () {
      expect(normalizeMuacCm(115), closeTo(11.5, 0.001));
      expect(classifyMuac(114), NutritionClass.sam);
      expect(classifyMuac(125), NutritionClass.normal);
    });
  });

  group('WHO z-score', () {
    test('median weight sits on z = 0', () {
      final row = whoWfhBoys.firstWhere((r) => r.x == 80);
      expect(whoZScore(row.m, row), closeTo(0, 0.001));
    });

    test('the published -3 SD weight is about z = -3', () {
      final row = whoWfhGirls.firstWhere((r) => r.x == 65);
      final sd3 = row.m * math.pow(1 + row.l * row.s * -3, 1 / row.l);
      expect(whoZScore(sd3, row), closeTo(-3, 0.02));
    });

    test('a very light child is SAM by weight-for-height', () {
      final assessment = assessNutrition(
        weightKg: 7.0,
        heightCm: 80,
        ageYears: 3,
        gender: 'Male',
        muacCm: 13.5,
      );
      expect(assessment.whz, isNotNull);
      expect(assessment.whz!, lessThan(-3));
      expect(assessment.status, NutritionClass.sam);
      expect(assessment.referToOtp, isTrue);
      expect(assessment.referToSfp, isFalse);
    });

    test('median child with a normal MUAC is not referred', () {
      final row = whoWfhBoys.firstWhere((r) => r.x == 80);
      final assessment = assessNutrition(
        weightKg: row.m,
        heightCm: 80,
        ageYears: 3,
        gender: 'Male',
        muacCm: 13.5,
      );
      expect(assessment.whz!, closeTo(0, 0.05));
      expect(assessment.status, NutritionClass.normal);
      expect(assessment.referToOtp, isFalse);
    });

    test('SAM by MUAC wins even when weight-for-height is normal', () {
      final row = whoWfhBoys.firstWhere((r) => r.x == 80);
      final assessment = assessNutrition(
        weightKg: row.m,
        heightCm: 80,
        ageYears: 2,
        gender: 'Male',
        muacCm: 11.0,
      );
      expect(assessment.muacStatus, NutritionClass.sam);
      expect(assessment.status, NutritionClass.sam);
      expect(assessment.referToOtp, isTrue);
    });

    test('MAM goes to supplementary feeding, not OTP', () {
      final assessment = assessNutrition(
        muacCm: 12.0,
        ageYears: 2,
        gender: 'Female',
      );
      expect(assessment.status, NutritionClass.mam);
      expect(assessment.referToOtp, isFalse);
      expect(assessment.referToSfp, isTrue);
    });

    test('oedema is complicated SAM and is not an OTP-only flag', () {
      final assessment = assessNutrition(
        muacCm: 14,
        ageYears: 3,
        gender: 'Female',
        oedema: true,
      );
      expect(assessment.status, NutritionClass.sam);
      expect(assessment.needsInpatient, isTrue);
      expect(assessment.referToOtp, isFalse);
    });

    test('no measurements stay unknown', () {
      final assessment = assessNutrition(ageYears: 2, gender: 'Male');
      expect(assessment.status, NutritionClass.unknown);
      expect(assessment.referToOtp, isFalse);
    });

    test('z-score is skipped when sex is missing', () {
      final assessment = assessNutrition(weightKg: 8, heightCm: 80, ageYears: 3);
      expect(assessment.whz, isNull);
      expect(assessment.notesEn.join(' '), contains('Sex is required'));
    });

    test('BMI-for-age uses the mid-year month when only years are known', () {
      final assessment = assessNutrition(
        weightKg: 30,
        heightCm: 140,
        ageYears: 10,
        gender: 'Female',
      );
      expect(assessment.bmi, isNotNull);
      expect(assessment.bmiz, isNotNull);
      expect(assessment.usedAgeMidpoint, isTrue);
    });

    test('LMS interpolation stays between neighbouring medians', () {
      final below = whoWfhBoys.firstWhere((r) => r.x == 80);
      final above = whoWfhBoys.firstWhere((r) => r.x == 80.5);
      final mid = interpolateLms(whoWfhBoys, 80.25)!;
      expect(mid.m, inInclusiveRange(
        math.min(below.m, above.m),
        math.max(below.m, above.m),
      ));
      expect(whoZScore(mid.m, mid)!, closeTo(0, 0.02));
    });
  });

  group('triage', () {
    test('quiet vitals are routine green', () {
      final result = evaluateTriage(const VitalsInput(
        temperatureC: 36.8,
        bloodPressure: '120/80',
        muacCm: 14,
        ageYears: 3,
      ));
      expect(result.level, TriageLevel.green);
      expect(result.score, 0);
    });

    test('very high fever is an emergency', () {
      final result = evaluateTriage(const VitalsInput(temperatureC: 39.8));
      expect(result.level, TriageLevel.red);
    });

    test('low systolic pressure is an emergency', () {
      final result = evaluateTriage(const VitalsInput(bloodPressure: '80/50'));
      expect(result.level, TriageLevel.red);
      expect(result.systolic, 80);
    });

    test('unconscious forces red even with normal temperature', () {
      final result = evaluateTriage(const VitalsInput(
        temperatureC: 36.7,
        dangerSigns: ['unconscious'],
      ));
      expect(result.level, TriageLevel.red);
      expect(result.reasonsEn.join(' '), contains('unconscious'));
    });

    test('moderate fever without a critical sign is urgent', () {
      final result = evaluateTriage(const VitalsInput(temperatureC: 38.2));
      expect(result.level, TriageLevel.yellow);
    });

    test('SAM muac scores as emergency in a child', () {
      final result = evaluateTriage(const VitalsInput(muacCm: 11.0, ageYears: 2));
      expect(result.level, TriageLevel.red);
    });

    test('adult MUAC does not use the child cut-off', () {
      final result = evaluateTriage(const VitalsInput(muacCm: 11.0, ageYears: 30));
      expect(result.level, TriageLevel.green);
    });

    test('implausible temperature is not scored', () {
      final result = evaluateTriage(const VitalsInput(temperatureC: 10));
      expect(result.level, TriageLevel.green);
      expect(result.reasonsEn.join(' '), contains('implausible'));
    });

    test('the queue puts red before yellow before green, then by arrival', () {
      final items = [
        _Q('green-late', TriageLevel.green, DateTime(2026, 1, 1, 9)),
        _Q('red-late', TriageLevel.red, DateTime(2026, 1, 1, 11)),
        _Q('yellow', TriageLevel.yellow, DateTime(2026, 1, 1, 8)),
        _Q('red-early', TriageLevel.red, DateTime(2026, 1, 1, 7)),
      ];
      final sorted = sortByTriage<_Q>(
        items,
        triage: (item) => TriageResult(
          score: 0,
          level: item.level,
          reasonsEn: const [],
          reasonsAr: const [],
          systolic: null,
          diastolic: null,
        ),
        arrived: (item) => item.arrived,
      );
      expect(sorted.map((e) => e.id).toList(), ['red-early', 'red-late', 'yellow', 'green-late']);
    });
  });

  group('clinical decision support', () {
    test('fever and chills suggest malaria and the AL weight band', () {
      final suggestions = suggestClinicalCare(const CdsInput(
        temperatureC: 39,
        weightKg: 18,
        symptoms: ['fever', 'chills'],
      ));
      final malaria = suggestions.firstWhere((s) => s.id == 'malaria');
      expect(malaria.icd10, 'B50.9');
      expect(malaria.likelihood, 'likely');
      expect(malaria.actionsEn.join(' '), contains('2 tablet'));
    });

    test('a positive RDT confirms malaria', () {
      final suggestions = suggestClinicalCare(const CdsInput(
        labs: [CdsLab(testType: 'Malaria', result: 'Positive')],
      ));
      expect(suggestions.singleWhere((s) => s.id == 'malaria').likelihood, 'confirmed');
    });

    test('a negative RDT does not keep a malaria suggestion', () {
      final suggestions = suggestClinicalCare(const CdsInput(
        temperatureC: 39,
        symptoms: ['fever', 'chills'],
        labs: [CdsLab(testType: 'Malaria', result: 'Negative')],
      ));
      expect(suggestions.where((s) => s.id == 'malaria'), isEmpty);
    });

    test('diarrhea suggests ORS and zinc', () {
      final suggestions = suggestClinicalCare(const CdsInput(
        ageYears: 3,
        symptoms: ['diarrhea'],
      ));
      final text = suggestions.singleWhere((s) => s.id == 'diarrhea').actionsEn.join(' ');
      expect(text, contains('ORS'));
      expect(text, contains('Zinc 20 mg'));
    });

    test('low MUAC suggests SAM and OTP', () {
      final suggestions = suggestClinicalCare(const CdsInput(
        ageYears: 2,
        gender: 'Male',
        muacCm: 11.0,
      ));
      final sam = suggestions.singleWhere((s) => s.id == 'sam');
      expect(sam.icd10, 'E43');
      expect(sam.actionsEn.join(' '), contains('OTP'));
      expect(sam.referral, isTrue);
    });

    test('cough and fast breathing suggest amoxicillin, chest indrawing refers', () {
      final mild = suggestClinicalCare(const CdsInput(
        ageYears: 3,
        temperatureC: 38.4,
        symptoms: ['cough', 'fast_breathing'],
      ));
      expect(mild.singleWhere((s) => s.id == 'pneumonia').actionsEn.join(' '), contains('amoxicillin'));
      expect(mild.singleWhere((s) => s.id == 'pneumonia').referral, isFalse);

      final severe = suggestClinicalCare(const CdsInput(
        ageYears: 2,
        symptoms: ['cough'],
        dangerSigns: ['chest_indrawing'],
      ));
      expect(severe.singleWhere((s) => s.id == 'pneumonia').referral, isTrue);
    });

    test('blood pressure at 186 refers, sugar at 250 suggests diabetes, low Hb is anemia', () {
      final pressure = suggestClinicalCare(const CdsInput(systolic: 186, diastolic: 110, ageYears: 50, gender: 'Male'));
      expect(pressure.singleWhere((s) => s.id == 'hypertension').referral, isTrue);

      final sugar = suggestClinicalCare(const CdsInput(
        labs: [CdsLab(testType: 'Blood Sugar', result: '250')],
      ));
      expect(sugar.singleWhere((s) => s.id == 'diabetes').icd10, 'E11.9');

      final hb = suggestClinicalCare(const CdsInput(
        labs: [CdsLab(testType: 'Hemoglobin', result: '8.2')],
      ));
      expect(hb.singleWhere((s) => s.id == 'anemia').likelihood, 'confirmed');
    });

    test('a wound is offered as a possible diagnosis', () {
      final suggestions = suggestClinicalCare(const CdsInput(symptoms: ['wound']));
      expect(suggestions.single.icd10, 'T14.1');
    });
  });

  group('outbreak detector', () {
    test('a three-day cluster at least twice the baseline is a spike', () {
      final today = DateTime(2026, 11, 29);
      final series = <DailyDiagnosisCount>[
        for (var d = 4; d <= 17; d++)
          DailyDiagnosisCount(
            site: 'El Fasher',
            diagnosisKey: 'Malaria',
            day: today.subtract(Duration(days: d)),
            count: 1,
          ),
        DailyDiagnosisCount(site: 'El Fasher', diagnosisKey: 'Malaria', day: today, count: 3),
        DailyDiagnosisCount(
          site: 'El Fasher',
          diagnosisKey: 'Malaria',
          day: today.subtract(const Duration(days: 1)),
          count: 3,
        ),
        DailyDiagnosisCount(
          site: 'El Fasher',
          diagnosisKey: 'Malaria',
          day: today.subtract(const Duration(days: 2)),
          count: 2,
        ),
      ];
      final alerts = detectOutbreaks(series, today: today);
      expect(alerts, hasLength(1));
      expect(alerts.single.severity, 'spike');
      expect(alerts.single.recentCases, 8);
      expect(alerts.single.site, 'El Fasher');
    });

    test('a flat site does not alert', () {
      final today = DateTime(2026, 11, 29);
      final series = [
        for (var d = 0; d < 17; d++)
          DailyDiagnosisCount(
            site: 'Tawila',
            diagnosisKey: 'Diarrhea',
            day: today.subtract(Duration(days: d)),
            count: 1,
          ),
      ];
      expect(detectOutbreaks(series, today: today), isEmpty);
    });

    test('five cases with an empty baseline are a spike', () {
      final today = DateTime(2026, 11, 29);
      final alerts = detectOutbreaks(
        [
          DailyDiagnosisCount(site: 'Nyala', diagnosisKey: 'Pneumonia', day: today, count: 5),
        ],
        today: today,
      );
      expect(alerts.single.severity, 'spike');
      expect(alerts.single.ratio, double.infinity);
    });
  });

  group('pharmacy forecast', () {
    test('burn rate predicts days remaining and a low-stock flag', () {
      final today = DateTime(2026, 11, 29);
      final dispenses = [
        for (var d = 0; d < 10; d++)
          DispenseSample(at: today.subtract(Duration(days: d)), quantity: 10),
      ];
      final forecasts = forecastStock(
        [
          StockInput(
            id: 'amox',
            drugName: 'Amoxicillin 250mg',
            site: 'Tawila',
            available: 50,
            minLevel: 20,
            dispenses: dispenses,
          ),
        ],
        today: today,
      );
      final item = forecasts.single;
      // 100 tablets over 10 of the 14 window days → 100/14 per day.
      expect(item.dailyBurnRate, closeTo(100 / 14, 0.001));
      expect(item.daysRemaining, closeTo(50 / (100 / 14), 0.001));
      expect(item.lowStock, isTrue);
      expect(item.stockout, isFalse);
    });

    test('zero available is a stock-out and sorts above an expiry warning', () {
      final today = DateTime(2026, 11, 29);
      final forecasts = forecastStock(
        [
          StockInput(
            id: 'ors',
            drugName: 'ORS',
            site: 'Nyala',
            available: 40,
            minLevel: 10,
            expiry: today.add(const Duration(days: 20)),
            dispenses: const [],
          ),
          StockInput(
            id: 'rutf',
            drugName: 'RUTF',
            site: 'Geneina',
            available: 0,
            minLevel: 10,
            dispenses: const [],
          ),
        ],
        today: today,
      );
      expect(forecasts.first.id, 'rutf');
      expect(forecasts.first.stockout, isTrue);
      expect(forecasts.first.daysRemaining, isNull);
      expect(forecasts.last.expiryAlert, isTrue);
      expect(forecasts.last.lowStock, isFalse);
    });

    test('a past expiry date is expired and a far date is quiet', () {
      final today = DateTime(2026, 11, 29);
      final forecasts = forecastStock(
        [
          StockInput(
            id: 'old',
            drugName: 'Old batch',
            site: 'Zalingei',
            available: 15,
            minLevel: 5,
            expiry: today.subtract(const Duration(days: 1)),
            dispenses: const [],
          ),
          StockInput(
            id: 'fresh',
            drugName: 'Fresh batch',
            site: 'Zalingei',
            available: 80,
            minLevel: 10,
            expiry: today.add(const Duration(days: 200)),
            dispenses: const [],
          ),
        ],
        today: today,
      );
      final old = forecasts.singleWhere((f) => f.id == 'old');
      final fresh = forecasts.singleWhere((f) => f.id == 'fresh');
      expect(old.expired, isTrue);
      expect(fresh.needsAttention, isFalse);
    });
  });
}

class _Q {
  _Q(this.id, this.level, this.arrived);
  final String id;
  final TriageLevel level;
  final DateTime arrived;
}

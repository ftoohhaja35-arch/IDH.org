/* Ports of lib/algorithms/*.dart for the browser preview. Keep the cut-offs identical. */
(function (root) {
  const Nutrition = { normal: 'Normal', mam: 'MAM', sam: 'SAM', unknown: 'Unknown' };

  function normalizeMuacCm(raw) { return raw > 40 ? raw / 10 : raw; }

  function classifyMuac(muacCm) {
    const cm = normalizeMuacCm(muacCm);
    if (cm < 11.5) return Nutrition.sam;
    if (cm < 12.5) return Nutrition.mam;
    return Nutrition.normal;
  }

  function classifyZ(z) {
    if (z <= -3) return Nutrition.sam;
    if (z <= -2) return Nutrition.mam;
    return Nutrition.normal;
  }

  function whoZScore(measurement, row) {
    const l = row.l, m = row.m, s = row.s;
    if (measurement <= 0 || m <= 0 || s <= 0) return null;
    let z;
    if (Math.abs(l) < 1e-7) z = Math.log(measurement / m) / s;
    else z = (Math.pow(measurement / m, l) - 1) / (l * s);
    if (!Number.isFinite(z)) return null;
    if ((z > 3 || z < -3) && Math.abs(l) >= 1e-7) {
      const sdAt = (zv) => {
        const base = 1 + l * s * zv;
        if (base <= 0) return NaN;
        return m * Math.pow(base, 1 / l);
      };
      if (z > 3) {
        const sd3 = sdAt(3), sd2 = sdAt(2), gap = sd3 - sd2;
        if (Number.isFinite(sd3) && Math.abs(gap) >= 1e-9) z = 3 + (measurement - sd3) / gap;
      } else {
        const sd3 = sdAt(-3), sd2 = sdAt(-2), gap = sd2 - sd3;
        if (Number.isFinite(sd3) && Math.abs(gap) >= 1e-9) z = -3 - ((sd3 - measurement) / gap);
      }
    }
    return Number.isFinite(z) ? z : null;
  }

  function interpolate(table, x) {
    if (!table || !table.length) return null;
    const first = table[0], last = table[table.length - 1];
    if (x < first[0] - 0.001 || x > last[0] + 0.001) return null;
    const asRow = (p) => ({ x: p[0], l: p[1], m: p[2], s: p[3] });
    if (x <= first[0]) return asRow(first);
    if (x >= last[0]) return asRow(last);
    let lo = 0, hi = table.length - 1;
    while (hi - lo > 1) {
      const mid = (lo + hi) >> 1;
      if (table[mid][0] <= x) lo = mid; else hi = mid;
    }
    const a = table[lo], b = table[hi];
    const t = (x - a[0]) / (b[0] - a[0]);
    return { x, l: a[1] + (b[1] - a[1]) * t, m: a[2] + (b[2] - a[2]) * t, s: a[3] + (b[3] - a[3]) * t };
  }

  function tables() { return root.HopeWho || {}; }

  function assessNutrition(input) {
    const months = input.ageMonths != null ? input.ageMonths : (input.ageYears != null ? input.ageYears * 12 + 6 : null);
    const usedMid = input.ageMonths == null && input.ageYears != null && months != null;
    let muac = null, muacStatus = null;
    const muacApplies = months == null || (months >= 6 && months < 60);
    if (input.muacCm > 0) {
      muac = normalizeMuacCm(input.muacCm);
      if (muacApplies) muacStatus = classifyMuac(muac);
    }
    let whz = null, whzStatus = null, bmi = null, bmiz = null;
    const who = tables();
    const sex = input.gender === 'Male' ? 'Boys' : input.gender === 'Female' ? 'Girls' : null;
    if (input.weightKg > 0 && input.heightCm > 0 && sex) {
      bmi = input.weightKg / Math.pow(input.heightCm / 100, 2);
      const underTwo = months != null && months < 24;
      const primary = underTwo ? who['whoWfl' + sex] : who['whoWfh' + sex];
      const secondary = underTwo ? who['whoWfh' + sex] : who['whoWfl' + sex];
      const row = interpolate(primary, input.heightCm) || interpolate(secondary, input.heightCm);
      if (row) {
        whz = whoZScore(input.weightKg, row);
        if (whz != null) whzStatus = classifyZ(whz);
      }
      if (months != null && months >= 61 && months <= 228) {
        const bmiRow = interpolate(who['whoBmi' + sex], months);
        if (bmiRow) bmiz = whoZScore(bmi, bmiRow);
      }
    }
    const parts = [muacStatus, whzStatus].filter(Boolean);
    if (months != null && months >= 61 && bmiz != null) parts.push(classifyZ(bmiz));
    let status = Nutrition.unknown;
    if (input.oedema) status = Nutrition.sam;
    else if (parts.length) {
      status = parts.includes(Nutrition.sam) ? Nutrition.sam : parts.includes(Nutrition.mam) ? Nutrition.mam : Nutrition.normal;
    }
    const needsInpatient = !!input.oedema;
    return {
      status, muac, muacStatus, whz, whzStatus, bmi, bmiz,
      referToOtp: status === Nutrition.sam && !needsInpatient,
      referToSfp: status === Nutrition.mam,
      needsInpatient,
      usedAgeMidpoint: !!(usedMid && bmiz != null),
    };
  }

  function parseBp(raw) {
    if (!raw) return { systolic: null, diastolic: null };
    const m = String(raw).match(/(\d{2,3})\s*\/\s*(\d{2,3})/);
    if (!m) return { systolic: null, diastolic: null };
    const systolic = +m[1], diastolic = +m[2];
    if (systolic < 50 || systolic > 250 || diastolic < 20 || diastolic > 180 || diastolic >= systolic) {
      return { systolic: null, diastolic: null };
    }
    return { systolic, diastolic };
  }

  const critical = new Set(['unconscious', 'convulsions', 'chest_indrawing', 'severe_bleeding', 'unable_to_drink', 'respiratory_distress']);

  function evaluateTriage(input) {
    let score = 0, forced = false, anyThree = false;
    const reasons = [];
    const t = input.temperatureC;
    if (t != null) {
      if (t < 30 || t > 45) reasons.push('Temperature looks implausible');
      else {
        let p = 0;
        if (t < 35 || t >= 39.5) p = 3;
        else if (t < 36 || t >= 38.5) p = 2;
        else if (t >= 38) p = 1;
        score += p;
        if (p === 3) anyThree = true;
        if (p >= 2) reasons.push('Temperature ' + t.toFixed(1));
      }
    }
    const bp = parseBp(input.bloodPressure);
    if (bp.systolic != null) {
      const s = bp.systolic;
      let p = 0;
      if (s < 90 || s >= 180) p = 3;
      else if (s < 100 || s >= 160) p = 2;
      else if (s < 110) p = 1;
      score += p;
      if (p === 3) anyThree = true;
      if (p >= 2) reasons.push('Systolic ' + s);
    }
    const muacRelevant = input.ageYears == null || input.ageYears < 5;
    if (input.muacCm > 0 && muacRelevant) {
      const cm = normalizeMuacCm(input.muacCm);
      let p = 0;
      if (cm < 11.5) p = 3; else if (cm < 12.5) p = 1;
      score += p;
      if (p === 3) anyThree = true;
      if (p > 0) reasons.push('MUAC ' + cm.toFixed(1));
    }
    (input.dangerSigns || []).forEach((sign) => {
      if (critical.has(sign)) { forced = true; score += 3; reasons.push(sign); }
      else if (['lethargy', 'severe_dehydration', 'persistent_vomiting', 'stiff_neck'].includes(sign)) score += 2;
    });
    const level = (forced || score >= 5 || anyThree) ? 'red' : score >= 1 ? 'yellow' : 'green';
    return { score, level, reasons, systolic: bp.systolic, diastolic: bp.diastolic };
  }

  function sortByTriage(items, triage, arrived) {
    const rank = { red: 0, yellow: 1, green: 2 };
    return items.slice().sort((a, b) => rank[triage(a).level] - rank[triage(b).level] || arrived(a) - arrived(b));
  }

  function suggestClinicalCare(input) {
    const out = [];
    const sym = new Set(input.symptoms || []);
    const danger = new Set(input.dangerSigns || []);
    const fever = sym.has('fever') || (input.temperatureC != null && input.temperatureC >= 37.5);
    const lab = (name) => (input.labs || []).find((l) => l.testType.toLowerCase() === name.toLowerCase());
    const pos = (r) => r && /^(pos|positive|\+|موجب)/i.test(String(r.result).trim());
    const neg = (r) => r && /^(neg|negative|-|سالب)/i.test(String(r.result).trim());
    const malariaLab = lab('Malaria');
    const strong = sym.has('chills') || sym.has('headache') || sym.has('vomiting');
    if (pos(malariaLab) || (fever && !neg(malariaLab) && strong)) {
      const tablets = input.weightKg == null ? null : input.weightKg < 5 ? 0 : input.weightKg < 15 ? 1 : input.weightKg < 25 ? 2 : input.weightKg < 35 ? 3 : 4;
      out.push({
        id: 'malaria', icd10: 'B50.9', likelihood: pos(malariaLab) ? 'confirmed' : 'likely',
        titleEn: 'Malaria (P. falciparum, Darfur)', titleAr: 'ملاريا (فايسبارم، دارفور)',
        actionsEn: tablets > 0 ? 'Artemether-lumefantrine 20/120, ' + tablets + ' tablet(s) per dose, twice daily for 3 days.' : 'Do a malaria RDT. Artemether-lumefantrine by the WHO weight band.',
        actionsAr: 'أرتميثير-لوميفانترين حسب وزن منظمة الصحة.',
        referral: danger.has('unconscious') || danger.has('convulsions'),
      });
    }
    if (sym.has('diarrhea') || sym.has('bloody_diarrhea')) {
      out.push({
        id: sym.has('bloody_diarrhea') ? 'dysentery' : 'diarrhea',
        icd10: sym.has('bloody_diarrhea') ? 'A03.9' : 'A09',
        likelihood: 'likely',
        titleEn: sym.has('bloody_diarrhea') ? 'Bloody diarrhea / dysentery' : 'Acute diarrhea',
        titleAr: sym.has('bloody_diarrhea') ? 'إسهال مدمى' : 'إسهال حاد',
        actionsEn: 'Low-osmolarity ORS after each loose stool. ' + ((input.ageYears != null && input.ageYears >= 1) ? 'Zinc 20 mg daily for 10–14 days.' : 'Zinc 10 mg if under 6 months, otherwise 20 mg.'),
        actionsAr: 'محلول إماهة وزنك.',
        referral: danger.has('severe_dehydration') || danger.has('unable_to_drink'),
      });
    }
    const chest = danger.has('chest_indrawing') || danger.has('respiratory_distress');
    if (sym.has('cough') && (sym.has('fast_breathing') || chest || (input.temperatureC != null && input.temperatureC >= 38))) {
      out.push({
        id: 'pneumonia', icd10: 'J18.9', likelihood: 'likely',
        titleEn: chest ? 'Severe pneumonia' : 'Pneumonia', titleAr: chest ? 'التهاب رئوي شديد' : 'التهاب رئوي',
        actionsEn: chest ? 'Refer. Severe pneumonia.' : 'Amoxicillin using the WHO IMCI weight-band chart (40 mg/kg/dose twice daily for 5 days).',
        actionsAr: chest ? 'إحالة. التهاب رئوي شديد.' : 'أموكسيسيلين حسب جدول IMCI.',
        referral: chest,
      });
    }
    const nutrition = assessNutrition(input);
    if (nutrition.status === Nutrition.sam || nutrition.status === Nutrition.mam) {
      const sam = nutrition.status === Nutrition.sam;
      out.push({
        id: sam ? 'sam' : 'mam', icd10: sam ? 'E43' : 'E44.0', likelihood: 'likely',
        titleEn: sam ? 'Severe acute malnutrition' : 'Moderate acute malnutrition',
        titleAr: sam ? 'سوء تغذية شديد' : 'سوء تغذية متوسط',
        actionsEn: nutrition.needsInpatient ? 'Stabilisation centre, not OTP alone.' : sam ? 'Appetite test, then RUTF and OTP.' : 'Supplementary feeding (SFP), not OTP.',
        actionsAr: sam ? 'إحالة OTP أو مركز استقرار.' : 'تغذية تكميلية SFP.',
        referral: sam,
      });
    }
    if (sym.has('wound')) {
      out.push({ id: 'wound', icd10: 'T14.1', likelihood: 'possible', titleEn: 'Open wound', titleAr: 'جرح', actionsEn: 'Clean, dress, check tetanus.', actionsAr: 'نظّف وضمّد.', referral: false });
    }
    const sugarLab = lab('Blood Sugar');
    const sugar = sugarLab ? parseFloat(String(sugarLab.result).replace(',', '.')) : null;
    const sugarMg = sugar != null && sugar < 30 ? sugar * 18 : sugar;
    if (sym.has('known_diabetes') || (sugarMg != null && sugarMg >= 200)) {
      out.push({ id: 'diabetes', icd10: 'E11.9', likelihood: sugarMg >= 200 ? 'likely' : 'possible', titleEn: 'Diabetes', titleAr: 'سكري', actionsEn: sugarMg >= 300 ? 'Refer the same day.' : 'Counsel. Confirm before a new oral drug.', actionsAr: 'توعية، وأحِل إذا كان السكر مرتفعاً جداً.', referral: sugarMg >= 300 });
    }
    if ((input.systolic != null && input.systolic >= 140) || (input.diastolic != null && input.diastolic >= 90)) {
      const crisis = input.systolic >= 180 || input.diastolic >= 120;
      out.push({ id: 'hypertension', icd10: 'I10', likelihood: 'likely', titleEn: crisis ? 'Hypertensive emergency range' : 'Raised blood pressure', titleAr: 'ارتفاع ضغط الدم', actionsEn: crisis ? 'Recheck and refer the same day.' : 'Recheck. Amlodipine 5 mg is a common adult first line.', actionsAr: crisis ? 'إعادة القياس وإحالة اليوم.' : 'أعد القياس.', referral: crisis });
    }
    const hbLab = lab('Hemoglobin');
    const hb = hbLab ? parseFloat(hbLab.result) : null;
    if (hb != null && hb < 11) {
      out.push({ id: 'anemia', icd10: 'D64.9', likelihood: 'confirmed', titleEn: hb < 7 ? 'Severe anemia' : 'Anemia', titleAr: 'فقر دم', actionsEn: hb < 7 ? 'Refer. Hemoglobin under 7 g/dL.' : 'Iron per the national schedule.', actionsAr: 'حديد أو إحالة إذا أقل من 7.', referral: hb < 7 });
    }
    const rank = { confirmed: 0, likely: 1, possible: 2 };
    out.sort((a, b) => rank[a.likelihood] - rank[b.likelihood]);
    return out;
  }

  function dayKey(d) {
    const x = new Date(d);
    return x.getFullYear() + '-' + String(x.getMonth() + 1).padStart(2, '0') + '-' + String(x.getDate()).padStart(2, '0');
  }

  function detectOutbreaks(series, today) {
    const todayDate = new Date(today.getFullYear(), today.getMonth(), today.getDate());
    const grouped = {};
    series.forEach((row) => {
      if (!row.count || !row.diagnosisKey) return;
      const key = row.site + '||' + row.diagnosisKey;
      const day = dayKey(row.day);
      grouped[key] = grouped[key] || {};
      grouped[key][day] = (grouped[key][day] || 0) + row.count;
    });
    const alerts = [];
    Object.keys(grouped).forEach((key) => {
      const [site, diagnosis] = key.split('||');
      const byDay = grouped[key];
      let recent = 0, baseline = 0;
      for (let i = 0; i < 3; i++) recent += byDay[dayKey(new Date(todayDate.getTime() - i * 86400000))] || 0;
      for (let i = 3; i < 17; i++) baseline += byDay[dayKey(new Date(todayDate.getTime() - i * 86400000))] || 0;
      const expected = (baseline / 14) * 3;
      const ratio = expected <= 0 ? (recent > 0 ? Infinity : 0) : recent / expected;
      const spike = recent >= 5 && (expected <= 0 || recent >= expected * 2);
      const watch = !spike && recent >= 4 && expected > 0 && recent >= expected * 1.5;
      if (!spike && !watch) return;
      alerts.push({
        site, diagnosisKey: diagnosis, recentCases: recent, baselineCases: expected, ratio,
        severity: spike ? 'spike' : 'watch',
        messageEn: diagnosis + ' at ' + site + ': ' + recent + ' cases in 3 days versus ' + expected.toFixed(1) + ' expected.',
        messageAr: diagnosis + ' في ' + site + ': ' + recent + ' حالة خلال 3 أيام مقابل ' + expected.toFixed(1) + ' متوقعة.',
      });
    });
    alerts.sort((a, b) => (b.severity === 'spike') - (a.severity === 'spike') || b.recentCases - a.recentCases);
    return alerts;
  }

  function forecastStock(items, today) {
    const todayDate = new Date(today.getFullYear(), today.getMonth(), today.getDate());
    const start = todayDate.getTime() - 13 * 86400000;
    const horizon = todayDate.getTime() + 60 * 86400000;
    return items.map((item) => {
      let dispensed = 0;
      (item.dispenses || []).forEach((sample) => {
        const t = new Date(sample.at).setHours(0, 0, 0, 0);
        if (t >= start && t <= todayDate.getTime()) dispensed += sample.quantity;
      });
      const burn = dispensed / 14;
      const days = burn <= 0 ? null : item.available / burn;
      const expiry = item.expiry ? new Date(item.expiry).setHours(0, 0, 0, 0) : null;
      const expired = expiry != null && expiry < todayDate.getTime();
      const expiryAlert = expiry != null && !expired && expiry <= horizon;
      const stockout = item.available <= 0;
      const lowStock = stockout || item.available <= item.minLevel || (days != null && days < 14);
      return { ...item, dailyBurnRate: burn, daysRemaining: days, stockout, lowStock, expiryAlert, expired, needsAttention: stockout || lowStock || expiryAlert || expired };
    }).sort((a, b) => {
      const rank = (f) => f.stockout ? 0 : f.expired ? 1 : f.lowStock ? 2 : f.expiryAlert ? 3 : 4;
      return rank(a) - rank(b) || ((a.daysRemaining == null ? 9999 : a.daysRemaining) - (b.daysRemaining == null ? 9999 : b.daysRemaining));
    });
  }

  root.HopeAlgorithms = {
    Nutrition, normalizeMuacCm, classifyMuac, whoZScore, interpolate, assessNutrition,
    evaluateTriage, sortByTriage, suggestClinicalCare, detectOutbreaks, forecastStock, dayKey,
  };
})(typeof globalThis !== 'undefined' ? globalThis : this);

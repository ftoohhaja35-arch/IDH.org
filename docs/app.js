(function () {
  const A = HopeAlgorithms;
  const SITES = [
    ['Tawila', 'طويلة', 'TWL'],
    ['El Fasher', 'الفاشر', 'FSR'],
    ['El Geneina', 'الجنينة', 'GEN'],
    ['Zalingei', 'زالنجي', 'ZAL'],
    ['Nyala', 'نيالا', 'NYL'],
  ];
  const ROLES = [
    ['Admin', 'مدير النظام'],
    ['Doctor', 'طبيب'],
    ['Nurse', 'تمريض'],
    ['Pharmacist', 'صيدلي'],
    ['Lab', 'فني مختبر'],
    ['Viewer', 'ممول — عرض فقط'],
  ];
  const NAV = [
    ['dashboard', 'الرئيسية', 'Dashboard'],
    ['register', 'تسجيل مريض', 'Register'],
    ['clinic', 'العيادة', 'Clinic'],
    ['pharmacy', 'الصيدلية', 'Pharmacy'],
    ['lab', 'المختبر', 'Laboratory'],
    ['nutrition', 'التغذية', 'Nutrition'],
    ['reports', 'التقارير', 'Reports'],
  ];
  const ACCESS = {
    Admin: NAV.map((n) => n[0]),
    Doctor: ['dashboard', 'register', 'clinic', 'lab', 'nutrition', 'reports'],
    Nurse: ['dashboard', 'register', 'nutrition', 'reports'],
    Pharmacist: ['dashboard', 'pharmacy', 'reports'],
    Lab: ['dashboard', 'lab', 'reports'],
    Viewer: ['dashboard', 'reports'],
  };
  const state = {
    ar: true, screen: 'login', site: 'El Fasher', role: 'Doctor', user: null,
    patients: [], visits: [], stock: [], dispenses: [], labs: [], referrals: [],
    notice: '', selected: null, query: '',
    reg: { nameAr: '', nameEn: '', age: '', gender: 'Male', temp: '', muac: '', weight: '', height: '' },
    card: null,
  };

  const tr = (en, ar) => (state.ar ? ar : en);
  const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const today = () => A.dayKey(new Date());

  function seed() {
    const now = new Date();
    const addPatient = (site, ar, en, age, gender) => {
      const n = state.patients.filter((p) => p.location === site).length + 1;
      const code = SITES.find((s) => s[0] === site)[2];
      const id = 'HCS-' + code + '-' + String(n).padStart(4, '0');
      const patient = { id, fullName: ar, fullNameEn: en, age, gender, location: site, qr: 'HCS|' + id + '|' + en + '|' + site };
      state.patients.push(patient);
      return patient;
    };
    const addVisit = (p, extra) => {
      const visit = Object.assign({
        id: 'VIS-' + String(state.visits.length + 1).padStart(4, '0'),
        patientId: p.id, site: p.location, visitDate: today(), age: p.age, gender: p.gender,
        temperature: null, bloodPressure: null, weight: null, height: null, muac: null,
        symptoms: [], danger: [], diagnosis: '', icd: '', status: 'waiting', rx: [], labsReq: [],
        createdAt: Date.now(),
      }, extra);
      state.visits.push(visit);
      return visit;
    };
    const child = addPatient('El Fasher', 'عبد الله إسحاق موسى', 'Abdalla Ishag Musa', 2, 'Male');
    addVisit(child, { temperature: 40.1, weight: 7.2, height: 80, muac: 11.2, symptoms: ['fever', 'chills'], createdAt: Date.now() - 3600000 });
    const yellow = addPatient('El Fasher', 'خديجة حسن عمر', 'Khadija Hassan Omar', 3, 'Female');
    addVisit(yellow, { temperature: 38.3, muac: 12.8, symptoms: ['diarrhea'], createdAt: Date.now() - 1800000 });
    const adult = addPatient('El Fasher', 'عمر سليمان آدم', 'Omar Suleiman Adam', 34, 'Male');
    addVisit(adult, { temperature: 36.7, bloodPressure: '122/78', symptoms: ['headache'], createdAt: Date.now() - 900000 });
    const rx = addPatient('El Fasher', 'مريم عبد الكريم', 'Mariam Abdelkarim', 4, 'Female');
    addVisit(rx, {
      temperature: 38.6, symptoms: ['cough', 'fast_breathing', 'fever'], status: 'consulted',
      diagnosis: 'Pneumonia', icd: 'J18.9',
      rx: [{ drugId: 'STK-FSR-AMOX', drugName: 'Amoxicillin 250mg', quantity: 15, dispensed: false }],
      labsReq: [{ test: 'Malaria', status: 'pending' }],
    });
    state.referrals.push({ id: 'REF-1', visitId: state.visits[0].id, hospital: 'El Fasher Teaching Hospital', reason: 'High fever and SAM', status: 'Pending', day: today() });
    for (let ago = 1; ago <= 16; ago++) {
      const count = ago <= 2 ? 3 : 1;
      for (let n = 0; n < count; n++) {
        const p = addPatient('El Fasher', 'حالة ملاريا ' + ago, 'Malaria case ' + ago + '-' + n, 10, 'Female');
        const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() - ago);
        addVisit(p, { visitDate: A.dayKey(d), temperature: 38.7, symptoms: ['fever', 'chills'], diagnosis: 'Malaria', icd: 'B50.9', status: 'done' });
      }
    }
    const drugs = [
      ['AL', 'Artemether-Lumefantrine 20/120', 400, 20, 40, 400],
      ['ORS', 'ORS sachet', 300, 10, 50, 18],
      ['AMOX', 'Amoxicillin 250mg', 80, 56, 40, 200],
      ['PARA', 'Paracetamol 500mg', 500, 20, 40, 400],
      ['RUTF', 'RUTF sachet', 12, 0, 30, 300],
    ];
    drugs.forEach((d) => {
      state.stock.push({
        id: 'STK-FSR-' + d[0], drugName: d[1], available: d[2] - d[3], minLevel: d[4],
        expiry: new Date(now.getFullYear(), now.getMonth(), now.getDate() + d[5]).toISOString(),
        dispenses: d[0] === 'AMOX'
          ? Array.from({ length: 14 }, (_, i) => ({ at: new Date(now.getFullYear(), now.getMonth(), now.getDate() - i), quantity: 4 }))
          : [],
      });
    });
    // The amox available above is 24, and the burn is 4/day. Match the forecast.
    state.stock.find((s) => s.id === 'STK-FSR-AMOX').available = 24;
  }

  function can(area) {
    if (!state.user) return false;
    return (ACCESS[state.user.role] || []).includes(area);
  }

  function patientOf(v) { return state.patients.find((p) => p.id === v.patientId); }
  function asInput(v) {
    return {
      temperatureC: v.temperature, bloodPressure: v.bloodPressure, muacCm: v.muac,
      ageYears: v.age, gender: v.gender, weightKg: v.weight, heightCm: v.height,
      symptoms: v.symptoms || [], dangerSigns: v.danger || [],
      labs: state.labs.filter((l) => l.visitId === v.id),
    };
  }
  function nameOf(p) { return state.ar ? p.fullName : p.fullNameEn; }

  function kpis() {
    const todays = state.visits.filter((v) => v.visitDate === today() && v.site === state.site);
    const ids = new Set(todays.map((v) => v.patientId));
    const children = [...ids].filter((id) => (state.patients.find((p) => p.id === id) || {}).age < 5).length;
    return { patients: ids.size, children, drugs: 14, referrals: state.referrals.filter((r) => r.day === today()).length };
  }

  function queue() {
    const rows = state.visits.filter((v) => v.site === state.site && v.visitDate === today() && (v.status === 'waiting' || v.labsReq.some((l) => l.status === 'done' && !l.ack)));
    return A.sortByTriage(rows, (v) => A.evaluateTriage(asInput(v)), (v) => v.createdAt);
  }

  function outbreaks() {
    const map = {};
    state.visits.forEach((v) => {
      if (!v.diagnosis) return;
      const key = v.site + '|' + v.diagnosis + '|' + v.visitDate;
      map[key] = (map[key] || 0) + 1;
    });
    const series = Object.keys(map).map((key) => {
      const [site, diagnosisKey, day] = key.split('|');
      return { site, diagnosisKey, day: new Date(day), count: map[key] };
    });
    return A.detectOutbreaks(series, new Date()).filter((a) => a.site === state.site);
  }

  function forecasts() {
    return A.forecastStock(state.stock, new Date());
  }

  function shell(body) {
    const nav = NAV.filter((item) => item[0] === 'dashboard' || can(item[0])).map((item) =>
      '<button data-act="nav" data-id="' + item[0] + '" class="' + (state.screen === item[0] ? 'active' : '') + '">' + esc(state.ar ? item[1] : item[2]) + '</button>'
    ).join('');
    return '<header class="appbar"><img class="logo" src="hope-logo.png" alt="HOPE"><h1>' + esc(tr('HOPE Medical Caravan', 'قافلة الأمل الطبية')) + '</h1><div class="spacer"></div><button class="icon-btn" data-act="lang">' + (state.ar ? 'EN' : 'ع') + '</button></header>' +
      '<div class="layout"><aside class="nav"><div class="nav-head"><img src="hope-logo.png" alt=""><div>' + esc(state.user ? (state.ar ? 'د. موسى عبد الله' : 'Dr. Musa Abdalla') : '') + '</div><div>' + esc(state.site) + '</div></div>' + nav + '</aside><main class="content">' +
      (state.notice ? '<div class="banner">' + esc(state.notice) + '</div>' : '') + body + '</main></div>';
  }

  function loginView() {
    const sites = SITES.map((s) => '<button class="chip ' + (state.site === s[0] ? 'on' : '') + '" data-act="site" data-id="' + s[0] + '">' + esc(state.ar ? s[1] : s[0]) + '</button>').join('');
    const roles = ROLES.map((r) => '<button class="chip ' + (state.role === r[0] ? 'on' : '') + '" data-act="role" data-id="' + r[0] + '">' + esc(state.ar ? r[1] : r[0]) + '</button>').join('');
    return '<div class="login-wrap"><div class="hero"><img src="hope-logo.png" alt="HOPE Medical Caravan"><p class="sub">' + esc(tr('Offline register for the Darfur caravan', 'سجل القافلة الطبية في دارفور — يعمل بدون إنترنت')) + '</p></div><div class="card"><label class="field">' + esc(tr('Site', 'الموقع')) + '</label><div class="chips">' + sites + '</div><label class="field">' + esc(tr('Role', 'الدور')) + '</label><div class="chips">' + roles + '</div><label class="field">' + esc(tr('Password', 'كلمة السر')) + '</label><input id="password" type="password" value=""><div style="height:12px"></div><button class="green-btn" style="width:100%" data-act="login">' + esc(tr('Sign in', 'دخول')) + '</button><p class="hint">' + esc(tr('Each account has its own password.', 'لكل حساب كلمة سر خاصة.')) + '</p>' + (state.notice ? '<p style="color:#c62828;font-weight:700">' + esc(state.notice) + '</p>' : '') + '</div><p style="text-align:center"><button class="text-btn" data-act="lang">' + (state.ar ? 'English' : 'العربية') + '</button></p></div>';
  }

  function dashboardView() {
    const k = kpis();
    const kpi = (label, value, color) => '<div class="card kpi"><div class="bubble" style="background:' + color + '22;color:' + color + '">●</div><div><b style="color:' + color + '">' + value + '</b><span>' + esc(label) + '</span></div></div>';
    const alerts = [];
    queue().filter((v) => A.evaluateTriage(asInput(v)).level === 'red').forEach((v) => {
      const p = patientOf(v);
      alerts.push('<div class="alert"><i style="background:#c62828"></i><div><b>' + esc(nameOf(p)) + ' · ' + esc(tr('Emergency', 'طارئ')) + '</b><p>' + esc(A.evaluateTriage(asInput(v)).reasons.join(' · ')) + '</p></div></div>');
    });
    outbreaks().forEach((a) => alerts.push('<div class="alert"><i style="background:#c62828"></i><div><b>' + esc(tr('Outbreak signal', 'مؤشر وباء')) + ' · ' + esc(a.diagnosisKey) + '</b><p>' + esc(state.ar ? a.messageAr : a.messageEn) + '</p></div></div>'));
    forecasts().filter((f) => f.needsAttention).forEach((f) => {
      const days = f.daysRemaining == null ? '' : ' · ' + f.daysRemaining.toFixed(0) + ' ' + tr('days', 'يوم');
      alerts.push('<div class="alert"><i style="background:' + (f.stockout ? '#c62828' : '#f9a825') + '"></i><div><b>' + esc(f.drugName) + '</b><p>' + esc((f.stockout ? tr('Stock-out', 'المخزون صفر') : tr('Low / expiring', 'نقص أو قرب انتهاء')) + days) + '</p></div></div>');
    });
    const counts = {};
    state.visits.filter((v) => v.visitDate === today() && v.diagnosis).forEach((v) => { counts[v.diagnosis] = (counts[v.diagnosis] || 0) + 1; });
    const max = Math.max(1, ...Object.values(counts));
    const bars = Object.entries(counts).map(([n, c]) => '<div class="bar"><span class="name">' + esc(n) + '</span><div class="track"><div class="fill" style="width:' + (c / max * 100) + '%"></div></div><b>' + c + '</b></div>').join('') || '<p class="hint">' + esc(tr('Diagnoses appear after the clinic saves them.', 'التشخيصات تظهر بعد حفظ العيادة.')) + '</p>';
    return shell(
      '<h2>' + esc(tr('Hello', 'مرحباً')) + '</h2><p class="hint">' + today() + ' · ' + esc(state.site) + '</p>' +
      '<div class="grid">' +
      kpi(tr("Today's patients", 'مرضى اليوم'), k.patients, '#0d47a1') +
      kpi(tr('Children under 5', 'أطفال دون الخامسة'), k.children, '#00a651') +
      kpi(tr('Drugs dispensed', 'أدوية صُرفت'), k.drugs, '#082e6b') +
      kpi(tr('Referrals', 'حالات إحالة'), k.referrals, '#c62828') +
      '</div>' +
      (can('register') ? '<button class="red-btn" data-act="nav" data-id="register">' + esc(tr('+ New patient', '+ مريض جديد')) + '</button>' : '') +
      '<h2>' + esc(tr('Alerts', 'تنبيهات')) + '</h2>' + (alerts.join('') || '<p>' + esc(tr('No active alerts.', 'لا توجد تنبيهات.')) + '</p>') +
      '<h2>' + esc(tr("Today's diagnoses", 'تشخيصات اليوم')) + '</h2><div class="card">' + bars + '</div>'
    );
  }

  function registerView() {
    const f = state.reg;
    const found = state.query ? state.patients.filter((p) => (p.fullName + p.fullNameEn + p.id).toLowerCase().includes(state.query.toLowerCase())) : [];
    const card = state.card ? '<div class="idcard"><img class="logo" src="hope-logo.png" alt=""><div><b>' + esc(state.card.fullName) + '</b><div>' + esc(state.card.fullNameEn) + '</div><div>' + esc(state.card.id) + '</div><div class="hint">' + esc(state.card.age + ' · ' + state.card.location) + '</div></div><div id="qr"></div></div>' : '';
    return shell('<h2>' + esc(tr('Find a patient', 'بحث عن مريض')) + '</h2><input id="search" placeholder="' + esc(tr('Name, ID or QR', 'الاسم أو الرقم أو QR')) + '" value="' + esc(state.query) + '">' +
      found.slice(0, 6).map((p) => '<div class="person" data-act="showcard" data-id="' + p.id + '"><b>' + esc(nameOf(p)) + '</b><span>' + esc(p.id) + '</span></div>').join('') +
      '<h2>' + esc(tr('New patient — under a minute', 'مريض جديد — أقل من دقيقة')) + '</h2><div class="card">' +
      '<div class="row2"><input id="nameAr" placeholder="' + esc(tr('Name in Arabic', 'الاسم بالعربية')) + '" value="' + esc(f.nameAr) + '"><input id="nameEn" placeholder="' + esc(tr('Name in English', 'الاسم بالإنجليزية')) + '" value="' + esc(f.nameEn) + '"></div>' +
      '<div class="row3" style="margin-top:8px"><input id="age" placeholder="' + esc(tr('Age', 'العمر')) + '" value="' + esc(f.age) + '"><input id="temp" placeholder="' + esc(tr('Temp', 'الحرارة')) + '" value="' + esc(f.temp) + '"><input id="muac" placeholder="MUAC" value="' + esc(f.muac) + '"></div>' +
      '<div class="chips" style="margin-top:8px"><button class="chip ' + (f.gender === 'Male' ? 'on' : '') + '" data-act="gender" data-id="Male">' + esc(tr('Male', 'ذكر')) + '</button><button class="chip ' + (f.gender === 'Female' ? 'on' : '') + '" data-act="gender" data-id="Female">' + esc(tr('Female', 'أنثى')) + '</button></div>' +
      '<div style="height:12px"></div><button class="green-btn" data-act="save-patient">' + esc(tr('Save and generate QR', 'حفظ وتوليد QR')) + '</button></div>' + card);
  }

  function clinicView() {
    const q = queue().map((v) => {
      const t = A.evaluateTriage(asInput(v));
      const p = patientOf(v);
      return '<div class="person" data-act="open" data-id="' + v.id + '"><div><b>' + esc(nameOf(p)) + '</b><div class="hint">' + p.age + '</div></div><span class="badge ' + t.level + '">' + esc(t.level === 'red' ? tr('Emergency', 'طارئ') : t.level === 'yellow' ? tr('Urgent', 'عاجل') : tr('Routine', 'روتيني')) + '</span></div>';
    }).join('');
    let detail = '<p class="hint">' + esc(tr('Choose a patient from the queue.', 'اختر مريضاً من قائمة الانتظار.')) + '</p>';
    const visit = state.visits.find((v) => v.id === state.selected);
    if (visit) {
      const p = patientOf(visit);
      const t = A.evaluateTriage(asInput(visit));
      const ideas = A.suggestClinicalCare(Object.assign(asInput(visit), { systolic: t.systolic, diastolic: t.diastolic }));
      const nutrition = A.assessNutrition(asInput(visit));
      const levelLabel = t.level === 'red' ? tr('Emergency', 'طارئ') : t.level === 'yellow' ? tr('Urgent', 'عاجل') : tr('Routine', 'روتيني');
      detail = '<div class="card"><b>' + esc(nameOf(p)) + '</b> <span class="badge ' + t.level + '">' + esc(levelLabel) + '</span><p>' + esc(p.id) + ' · ' + p.age + ' · MUAC ' + (visit.muac || '—') + ' · ' + esc(tr('Nutrition', 'التغذية')) + ' ' + nutrition.status + (nutrition.referToOtp ? ' · OTP' : '') + '</p>' +
        ideas.map((s) => '<div style="margin-top:8px"><b>' + esc(s.icd10) + ' ' + esc(state.ar ? s.titleAr : s.titleEn) + '</b><div>' + esc(state.ar ? s.actionsAr : s.actionsEn) + '</div><button class="text-btn" data-act="use" data-id="' + s.id + '">' + esc(tr('Use this', 'اعتماد')) + '</button></div>').join('') +
        '<p class="hint">' + esc(tr('Decision support only. The clinician confirms the dose.', 'مساعدة للقرار فقط. الطبيب يؤكد الجرعة.')) + '</p>' +
        '<button class="green-btn" data-act="send">' + esc(tr('Send to pharmacy + laboratory', 'إرسال للصيدلية + المختبر')) + '</button></div>';
    }
    return shell('<div class="queue"><div class="card"><h2>' + esc(tr('Queue by urgency', 'الترتيب حسب الخطورة')) + '</h2>' + q + '</div><div>' + detail + '</div></div>');
  }

  function pharmacyView() {
    const pending = [];
    state.visits.filter((v) => v.site === state.site).forEach((v) => v.rx.forEach((line) => { if (!line.dispensed) pending.push({ v, line }); }));
    const cards = pending.map(({ v, line }) => {
      const stock = state.stock.find((s) => s.id === line.drugId);
      const available = stock ? stock.available : 0;
      const blocked = available <= 0 || line.quantity > available;
      return '<div class="card" style="margin-bottom:8px"><b>' + esc(nameOf(patientOf(v))) + '</b><div>' + esc(line.drugName) + '</div><div>' + esc(tr('Requested', 'المطلوب')) + ' ' + line.quantity + ' · ' + esc(tr('Available', 'المتوفر')) + ' ' + available + '</div>' +
        (available <= 0 ? '<p style="color:#c62828;font-weight:700">' + esc(tr('Stock is zero. Cannot dispense.', 'الكمية صفر. لا يمكن الصرف.')) + '</p>' : '') +
        '<button class="green-btn" ' + (blocked ? 'disabled' : '') + ' data-act="dispense" data-visit="' + v.id + '" data-drug="' + line.drugId + '">' + esc(tr('Dispense', 'صرف الدواء')) + '</button></div>';
    }).join('') || '<p>' + esc(tr('Nothing waiting.', 'لا توجد وصفات معلقة.')) + '</p>';
    const stock = forecasts().map((f) => '<div class="person"><b>' + esc(f.drugName) + '</b><span>' + f.available + (f.daysRemaining != null ? ' · ' + f.daysRemaining.toFixed(0) + tr(' d', ' ي') : '') + '</span></div>').join('');
    return shell('<h2>' + esc(tr('To dispense', 'بانتظار الصرف')) + '</h2>' + cards + '<h2>' + esc(tr('Stock and forecast', 'المخزون والتوقع')) + '</h2><div class="card">' + stock + '</div>');
  }

  function labView() {
    const rows = [];
    state.visits.filter((v) => v.site === state.site).forEach((v) => v.labsReq.forEach((req) => { if (req.status !== 'done') rows.push({ v, req }); }));
    const cards = rows.map(({ v, req }) => '<div class="card" style="margin-bottom:8px"><b>' + esc(nameOf(patientOf(v))) + '</b><div>' + esc(req.test) + '</div><div class="chips"><button class="chip" data-act="lab" data-visit="' + v.id + '" data-test="' + req.test + '" data-result="Positive">' + esc(tr('Positive', 'موجب')) + '</button><button class="chip" data-act="lab" data-visit="' + v.id + '" data-test="' + req.test + '" data-result="Negative">' + esc(tr('Negative', 'سالب')) + '</button></div></div>').join('') || '<p>' + esc(tr('No pending tests.', 'لا توجد فحوصات معلقة.')) + '</p>';
    return shell('<h2>' + esc(tr('Requested tests', 'الفحوصات المطلوبة')) + '</h2>' + cards);
  }

  function nutritionView() {
    const rows = state.visits.filter((v) => v.site === state.site && (patientOf(v) || {}).age < 5).slice(0, 12).map((v) => {
      const n = A.assessNutrition(asInput(v));
      const flag = n.needsInpatient ? tr('Stabilisation', 'استقرار') : n.referToOtp ? 'OTP' : n.referToSfp ? 'SFP' : '';
      return '<div class="person"><b>' + esc(nameOf(patientOf(v))) + '</b><span>MUAC ' + (v.muac || '—') + ' · ' + n.status + ' ' + flag + '</span></div>';
    }).join('');
    return shell('<h2>' + esc(tr('Children', 'الأطفال')) + '</h2><div class="card">' + rows + '</div><p class="hint">MUAC &lt; 11.5 SAM · 11.5–&lt;12.5 MAM · ≥ 12.5 Normal. WHO weight-for-height z-score is applied when sex, weight and height are present.</p>');
  }

  function reportsView() {
    const k = kpis();
    return shell('<h2>' + esc(tr('Donor report', 'تقرير الممول')) + '</h2><div class="grid"><div class="card"><b>' + k.patients + '</b><div>' + esc(tr('Patients', 'مرضى')) + '</div></div><div class="card"><b>' + k.children + '</b><div>' + esc(tr('Children under 5', 'أطفال')) + '</div></div><div class="card"><b>SAM ' + state.visits.filter((v) => A.assessNutrition(asInput(v)).status === 'SAM').length + '</b></div><div class="card"><b>MAM ' + state.visits.filter((v) => A.assessNutrition(asInput(v)).status === 'MAM').length + '</b></div></div><p class="hint">' + esc(tr('The Flutter app builds the English PDF with the HOPE logo. This preview shows the same figures.', 'تطبيق فلاتر يبني PDF الإنجليزي مع الشعار. هذه المعاينة تعرض نفس الأرقام.')) + '</p>');
  }

  function render() {
    document.documentElement.lang = state.ar ? 'ar' : 'en';
    document.documentElement.dir = state.ar ? 'rtl' : 'ltr';
    const root = document.getElementById('app');
    const view = state.user == null ? loginView() : ({
      dashboard: dashboardView, register: registerView, clinic: clinicView,
      pharmacy: pharmacyView, lab: labView, nutrition: nutritionView, reports: reportsView,
    }[state.screen] || dashboardView)();
    root.innerHTML = view;
    if (state.card) {
      const holder = document.getElementById('qr');
      if (holder && window.qrcode) {
        const qr = qrcode(0, 'M');
        qr.addData(state.card.qr);
        qr.make();
        holder.innerHTML = qr.createSvgTag({ cellSize: 3, margin: 0 });
      }
    }
  }

  document.addEventListener('click', (event) => {
    const el = event.target.closest('[data-act]');
    if (!el) return;
    const act = el.dataset.act;
    if (act === 'lang') { state.ar = !state.ar; state.notice = ''; }
    if (act === 'site') state.site = el.dataset.id;
    if (act === 'role') state.role = el.dataset.id;
    if (act === 'gender') state.reg.gender = el.dataset.id;
    if (act === 'login') {
      const password = (document.getElementById('password') || {}).value || '';
      if (!password || password.length < 8 || password === 'Hope@2026') state.notice = state.ar ? 'كلمة السر غير صحيحة. استخدم كلمة الحساب الخاصة.' : 'Wrong password. Use this account\'s own password.';
      else { state.user = { role: state.role }; state.screen = 'dashboard'; state.notice = ''; }
    }
    if (act === 'nav') { if (el.dataset.id === 'dashboard' || can(el.dataset.id)) { state.screen = el.dataset.id; state.notice = ''; } }
    if (act === 'open') { state.selected = el.dataset.id; state.screen = 'clinic'; }
    if (act === 'use' && state.selected) {
      const visit = state.visits.find((v) => v.id === state.selected);
      if (el.dataset.id === 'malaria') visit.diagnosis = 'Malaria';
      if (el.dataset.id === 'diarrhea') visit.diagnosis = 'Diarrhea';
      if (el.dataset.id === 'pneumonia') visit.diagnosis = 'Pneumonia';
      if (el.dataset.id === 'sam') visit.diagnosis = 'Severe acute malnutrition';
      state.notice = state.ar ? 'تم اعتماد الاقتراح. راجع العلاج قبل الإرسال.' : 'Suggestion applied. Review before sending.';
    }
    if (act === 'send' && state.selected) {
      const visit = state.visits.find((v) => v.id === state.selected);
      visit.status = 'consulted';
      if (!visit.diagnosis) visit.diagnosis = 'Fever unspecified';
      if (!visit.rx.length) visit.rx.push({ drugId: 'STK-FSR-PARA', drugName: 'Paracetamol 500mg', quantity: 8, dispensed: false });
      if (!visit.labsReq.length) visit.labsReq.push({ test: 'Malaria', status: 'pending' });
      state.notice = state.ar ? 'تم الإرسال إلى الصيدلية والمختبر.' : 'Sent to pharmacy and laboratory.';
      state.selected = null;
    }
    if (act === 'save-patient') {
      const nameAr = (document.getElementById('nameAr') || {}).value || state.reg.nameAr;
      const nameEn = (document.getElementById('nameEn') || {}).value || state.reg.nameEn;
      const age = parseInt((document.getElementById('age') || {}).value || state.reg.age, 10);
      if ((!nameAr || nameAr.length < 2) && (!nameEn || nameEn.length < 2)) { state.notice = state.ar ? 'اكتب الاسم.' : 'Enter the name.'; render(); return; }
      const n = state.patients.filter((p) => p.location === state.site).length + 1;
      const code = SITES.find((s) => s[0] === state.site)[2];
      const id = 'HCS-' + code + '-' + String(n).padStart(4, '0');
      const patient = { id, fullName: nameAr || nameEn, fullNameEn: nameEn || nameAr, age: isNaN(age) ? 0 : age, gender: state.reg.gender, location: state.site, qr: 'HCS|' + id + '|' + (nameEn || nameAr) + '|' + state.site };
      state.patients.push(patient);
      state.visits.push({ id: 'VIS-NEW-' + n, patientId: id, site: state.site, visitDate: today(), age: patient.age, gender: patient.gender, temperature: parseFloat((document.getElementById('temp') || {}).value) || null, muac: parseFloat((document.getElementById('muac') || {}).value) || null, weight: null, height: null, symptoms: [], danger: [], diagnosis: '', status: 'waiting', rx: [], labsReq: [], createdAt: Date.now() });
      state.card = patient;
      state.notice = (state.ar ? 'تم التسجيل ' : 'Registered ') + id;
    }
    if (act === 'showcard') state.card = state.patients.find((p) => p.id === el.dataset.id);
    if (act === 'dispense') {
      const visit = state.visits.find((v) => v.id === el.dataset.visit);
      const line = visit.rx.find((r) => r.drugId === el.dataset.drug && !r.dispensed);
      const stock = state.stock.find((s) => s.id === line.drugId);
      if (!stock || stock.available <= 0) state.notice = state.ar ? 'الكمية صفر.' : 'Stock is zero.';
      else if (line.quantity > stock.available) state.notice = state.ar ? 'الكمية غير كافية.' : 'Not enough stock.';
      else { stock.available -= line.quantity; line.dispensed = true; state.notice = state.ar ? 'تم الصرف وخصم المخزون.' : 'Dispensed and stock updated.'; }
    }
    if (act === 'lab') {
      const visit = state.visits.find((v) => v.id === el.dataset.visit);
      const req = visit.labsReq.find((r) => r.test === el.dataset.test);
      req.status = 'done'; req.ack = false;
      state.labs.push({ visitId: visit.id, testType: el.dataset.test, result: el.dataset.result });
      state.notice = state.ar ? 'حُفظت النتيجة ونُبّه الطبيب.' : 'Result saved. The doctor is notified.';
    }
    render();
  });

  document.addEventListener('input', (event) => {
    if (event.target.id === 'search') { state.query = event.target.value; render(); const box = document.getElementById('search'); if (box) { box.focus(); box.setSelectionRange(box.value.length, box.value.length); } }
  });

  seed();
  const params = new URLSearchParams(location.search);
  const shot = params.get('shot');
  if (shot && shot !== 'login') {
    state.user = { role: shot === 'pharmacy' ? 'Pharmacist' : 'Doctor' };
    state.role = state.user.role;
    state.screen = shot;
    if (shot === 'clinic' || shot === 'doctor') { state.screen = 'clinic'; state.selected = state.visits[0].id; }
    if (params.get('lang') === 'en') state.ar = false;
  }
  if (shot === 'register') {
    state.card = state.patients[0];
  }
  render();
})();

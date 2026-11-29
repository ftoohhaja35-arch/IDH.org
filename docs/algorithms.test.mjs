import fs from 'fs';
import vm from 'vm';
import assert from 'assert';

const context = { console, Math, Date, Set, Infinity, Number, Object, Array, String, parseFloat, parseInt };
context.globalThis = context;
vm.createContext(context);
vm.runInContext(fs.readFileSync(new URL('./who_lms.js', import.meta.url), 'utf8'), context);
vm.runInContext(fs.readFileSync(new URL('./algorithms.js', import.meta.url), 'utf8'), context);
const A = context.HopeAlgorithms;

assert.equal(A.classifyMuac(11.0), 'SAM');
assert.equal(A.classifyMuac(11.5), 'MAM');
assert.equal(A.classifyMuac(12.4), 'MAM');
assert.equal(A.classifyMuac(12.5), 'Normal');
assert.equal(A.classifyMuac(114), 'SAM');

const row = context.HopeWho.whoWfhBoys.find((r) => r[0] === 80);
const z = A.whoZScore(row[2], { l: row[1], m: row[2], s: row[3] });
assert.ok(Math.abs(z) < 0.001, 'median z ' + z);

const sam = A.assessNutrition({ weightKg: 7, heightCm: 80, ageYears: 3, gender: 'Male', muacCm: 13.5 });
assert.equal(sam.status, 'SAM');
assert.equal(sam.referToOtp, true);

const oedema = A.assessNutrition({ muacCm: 14, ageYears: 3, gender: 'Female', oedema: true });
assert.equal(oedema.needsInpatient, true);
assert.equal(oedema.referToOtp, false);

assert.equal(A.evaluateTriage({ temperatureC: 36.8, bloodPressure: '120/80', muacCm: 14, ageYears: 3 }).level, 'green');
assert.equal(A.evaluateTriage({ temperatureC: 39.8 }).level, 'red');
assert.equal(A.evaluateTriage({ temperatureC: 38.2 }).level, 'yellow');
assert.equal(A.evaluateTriage({ temperatureC: 36.7, dangerSigns: ['unconscious'] }).level, 'red');

const ideas = A.suggestClinicalCare({ temperatureC: 39, weightKg: 18, symptoms: ['fever', 'chills'] });
assert.ok(ideas.find((s) => s.id === 'malaria').actionsEn.includes('2 tablet'));
assert.equal(A.suggestClinicalCare({ labs: [{ testType: 'Malaria', result: 'Negative' }], temperatureC: 39, symptoms: ['fever', 'chills'] }).some((s) => s.id === 'malaria'), false);

const today = new Date(2026, 10, 29);
const series = [];
for (let d = 4; d <= 17; d++) series.push({ site: 'El Fasher', diagnosisKey: 'Malaria', day: new Date(2026, 10, 29 - d), count: 1 });
series.push({ site: 'El Fasher', diagnosisKey: 'Malaria', day: today, count: 3 });
series.push({ site: 'El Fasher', diagnosisKey: 'Malaria', day: new Date(2026, 10, 28), count: 3 });
series.push({ site: 'El Fasher', diagnosisKey: 'Malaria', day: new Date(2026, 10, 27), count: 2 });
const alerts = A.detectOutbreaks(series, today);
assert.equal(alerts.length, 1);
assert.equal(alerts[0].severity, 'spike');

const forecasts = A.forecastStock([{
  id: 'amox', drugName: 'Amoxicillin', available: 50, minLevel: 20,
  dispenses: Array.from({ length: 10 }, (_, i) => ({ at: new Date(2026, 10, 29 - i), quantity: 10 })),
}], today);
assert.ok(Math.abs(forecasts[0].dailyBurnRate - 100 / 14) < 0.001);
assert.equal(forecasts[0].lowStock, true);

console.log('preview algorithms ok');

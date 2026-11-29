import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hope_caravan_app/data/memory_store.dart';
import 'package:hope_caravan_app/data/repository.dart';
import 'package:hope_caravan_app/data/sql_script.dart';
import 'package:hope_caravan_app/models/records.dart';

void main() {
  test('sqlite script keeps trigger bodies in one statement', () {
    final script = File('../database/schema_sqlite.sql').readAsStringSync();
    final statements = splitSqlScript(script);
    expect(statements.any((sql) => sql.contains('CREATE TABLE') && sql.contains('patients')), isTrue);
    final trigger = statements.where((sql) => sql.contains('trg_stock_avail_upd')).single;
    expect(trigger.contains('BEGIN'), isTrue);
    expect(trigger.trim().endsWith('END'), isTrue);
  });

  test('seeded caravan logs in, registers, dispenses and blocks a stock-out', () async {
    final repo = HopeRepository(MemoryStore(), now: () => DateTime(2026, 11, 29, 9));
    await repo.init();

    await repo.resetUserPassword(id: 'user-doctor-fsr', password: 'Test#Doctor1');
    final doctor = await repo.login(site: 'El Fasher', role: 'Doctor', password: 'Test#Doctor1');
    expect(doctor, isNotNull);
    expect(await repo.login(site: 'El Fasher', role: 'Doctor', password: 'nope'), isNull);

    final created = await repo.registerPatient(
      fullName: 'طفل تجربة',
      fullNameEn: 'Trial Child',
      gender: 'Male',
      site: 'Tawila',
      age: 2,
      muac: 11.0,
      createdBy: doctor!.id,
    );
    expect(created.patient.id, startsWith('HCS-TWL-'));
    expect(created.patient.qrCode, contains(created.patient.id));
    expect(created.visit.triageColor, 'red');

    final snap = await repo.load();
    final nutrition = snap.nutrition.where((row) => row.visitId == created.visit.id).single;
    expect(nutrition.status, 'SAM');
    expect(nutrition.referToOtp, isTrue);

    final stockBefore = snap.stock.singleWhere((row) => row.id == 'STK-TWL-AMOX');
    expect(stockBefore.available, 24);

    await repo.saveConsultation(
      visitId: created.visit.id,
      doctorId: doctor.id,
      icd10: 'J18.9',
      diagnosis: 'Pneumonia',
      treatment: 'Amoxicillin',
      notes: null,
      symptoms: const ['cough'],
      dangerSigns: const [],
      prescriptions: [
        const RxLine(
          drugId: 'STK-TWL-AMOX',
          drugName: 'Amoxicillin 250mg',
          quantity: 15,
          dose: 'IMCI',
          dispensed: false,
        ),
      ],
      labTests: const ['Malaria'],
      refer: true,
      hospital: 'Tawila Rural Hospital',
      reason: 'Review',
    );
    expect(await repo.dispense(visitId: created.visit.id, drugId: 'STK-TWL-AMOX', dispensedBy: 'pharmacy'), isNull);
    final after = (await repo.load()).stock.singleWhere((row) => row.id == 'STK-TWL-AMOX');
    expect(after.available, 9);

    final tooMuch = await repo.registerPatient(
      fullName: 'بالغ',
      fullNameEn: 'Adult',
      gender: 'Female',
      site: 'El Geneina',
      age: 30,
    );
    await repo.saveConsultation(
      visitId: tooMuch.visit.id,
      doctorId: doctor.id,
      icd10: 'E43',
      diagnosis: 'Severe acute malnutrition',
      treatment: 'RUTF',
      notes: null,
      symptoms: const [],
      dangerSigns: const [],
      prescriptions: const [
        RxLine(drugId: 'STK-GEN-RUTF', drugName: 'RUTF sachet', quantity: 7, dose: 'OTP', dispensed: false),
      ],
      labTests: const [],
      refer: false,
      hospital: '',
      reason: '',
    );
    expect(
      await repo.dispense(visitId: tooMuch.visit.id, drugId: 'STK-GEN-RUTF', dispensedBy: 'pharmacy'),
      'stockout',
    );

    await repo.saveLabResult(
      visitId: created.visit.id,
      testType: 'Malaria',
      result: 'Positive',
      unit: 'RDT',
      labTech: 'lab',
    );
    final labs = (await repo.load()).labs.where((row) => row.visitId == created.visit.id);
    expect(labs.single.notified, isTrue);
    expect(labs.single.acknowledged, isFalse);
    expect((await repo.load()).pendingSync, greaterThan(0));
  });
}

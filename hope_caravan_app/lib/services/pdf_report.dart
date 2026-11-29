import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../clinical/catalog.dart';

class DonorReportData {
  const DonorReportData({
    required this.site,
    required this.from,
    required this.to,
    required this.patients,
    required this.childrenUnderFive,
    required this.drugsDispensed,
    required this.referrals,
    required this.sam,
    required this.mam,
    required this.diagnoses,
    required this.drugs,
    required this.generatedAt,
  });

  final String site;
  final DateTime from;
  final DateTime to;
  final int patients;
  final int childrenUnderFive;
  final int drugsDispensed;
  final int referrals;
  final int sam;
  final int mam;
  final Map<String, int> diagnoses;
  final Map<String, int> drugs;
  final DateTime generatedAt;
}

class PatientCardData {
  const PatientCardData({
    required this.id,
    required this.name,
    required this.nameEn,
    required this.ageLabel,
    required this.gender,
    required this.site,
    required this.qrPayload,
  });

  final String id;
  final String name;
  final String nameEn;
  final String ageLabel;
  final String gender;
  final String site;
  final String qrPayload;
}

Future<Uint8List> buildDonorPdf({
  required Uint8List logoBytes,
  required DonorReportData data,
}) async {
  final logo = pw.MemoryImage(logoBytes);
  final doc = pw.Document();
  final blue = PdfColor.fromHex('#0D47A1');
  final green = PdfColor.fromHex('#00A651');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      header: (context) => pw.Column(
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Image(logo, width: 150),
              pw.SizedBox(width: 16),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'HOPE Medical Caravan',
                      style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: blue),
                    ),
                    pw.Text(
                      'Donor report — English',
                      style: pw.TextStyle(fontSize: 12, color: green),
                    ),
                    pw.Text(
                      '${data.site}  ·  ${_day(data.from)} to ${_day(data.to)}',
                      style: const pw.TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Container(height: 3, color: blue),
          pw.SizedBox(height: 12),
        ],
      ),
      footer: (context) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'HOPE Caravan System V1.0  ·  Generated ${_day(data.generatedAt)}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
        ],
      ),
      build: (context) => [
        pw.Text(
          'This report summarises care recorded offline at the caravan and is meant for donors and programme review. It is not a clinical record.',
          style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800),
        ),
        pw.SizedBox(height: 14),
        pw.Row(
          children: [
            _metric('Patients seen', '${data.patients}', blue),
            _metric('Children under 5', '${data.childrenUnderFive}', green),
            _metric('Drugs dispensed', '${data.drugsDispensed}', blue),
            _metric('Referrals', '${data.referrals}', PdfColor.fromHex('#C62828')),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          children: [
            _metric('SAM', '${data.sam}', PdfColor.fromHex('#C62828')),
            _metric('MAM', '${data.mam}', PdfColor.fromHex('#F9A825')),
          ],
        ),
        pw.SizedBox(height: 16),
        _table('Diagnoses (ICD-10)', data.diagnoses, blue),
        pw.SizedBox(height: 14),
        _table('Medicines dispensed', data.drugs, green),
        pw.SizedBox(height: 16),
        pw.Text(
          'Sites covered by this programme: ${kSites.map((site) => site.en).join(', ')}.',
          style: const pw.TextStyle(fontSize: 10),
        ),
        pw.SizedBox(height: 6),
        pw.Text(
          'Nutrition classes use MUAC (SAM < 11.5 cm, MAM 11.5–<12.5 cm) and WHO weight-for-height z-scores. Figures are counted from the on-device register for the dates above.',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800),
        ),
      ],
    ),
  );
  return doc.save();
}

Future<Uint8List> buildPatientCardPdf({
  required Uint8List logoBytes,
  required PatientCardData data,
}) async {
  final logo = pw.MemoryImage(logoBytes);
  final doc = pw.Document();
  final blue = PdfColor.fromHex('#0D47A1');
  doc.addPage(
    pw.Page(
      pageFormat: const PdfPageFormat(240 * PdfPageFormat.mm, 140 * PdfPageFormat.mm),
      margin: const pw.EdgeInsets.all(16),
      build: (context) => pw.Container(
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: blue, width: 2),
          borderRadius: pw.BorderRadius.circular(8),
        ),
        padding: const pw.EdgeInsets.all(12),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.center,
                children: [
                  pw.Image(logo, width: 160),
                  pw.SizedBox(height: 8),
                  pw.Text(data.name, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: blue)),
                  pw.Text(data.nameEn, style: const pw.TextStyle(fontSize: 12)),
                  pw.SizedBox(height: 6),
                  pw.Text('ID  ${data.id}', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
                  pw.Text('${data.ageLabel}   ${data.gender}   ${data.site}', style: const pw.TextStyle(fontSize: 11)),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    'HOPE Medical Caravan — show this card at every visit.',
                    style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                  ),
                ],
              ),
            ),
            pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: data.qrPayload,
                  width: 90,
                  height: 90,
                ),
                pw.SizedBox(height: 4),
                pw.Text(data.id, style: const pw.TextStyle(fontSize: 8)),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return doc.save();
}

pw.Widget _metric(String label, String value, PdfColor color) {
  return pw.Expanded(
    child: pw.Container(
      margin: const pw.EdgeInsets.only(right: 6, bottom: 6),
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: color),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(value, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: color)),
          pw.Text(label, style: const pw.TextStyle(fontSize: 9)),
        ],
      ),
    ),
  );
}

pw.Widget _table(String title, Map<String, int> rows, PdfColor color) {
  final entries = rows.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(title, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: color)),
      pw.SizedBox(height: 6),
      if (entries.isEmpty)
        pw.Text('None in this period.', style: const pw.TextStyle(fontSize: 10))
      else
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey200),
              children: [
                _cell('Item', header: true),
                _cell('Count', header: true),
              ],
            ),
            for (final entry in entries)
              pw.TableRow(
                children: [
                  _cell(entry.key),
                  _cell('${entry.value}'),
                ],
              ),
          ],
        ),
    ],
  );
}

pw.Widget _cell(String text, {bool header = false}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.all(5),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: 10, fontWeight: header ? pw.FontWeight.bold : pw.FontWeight.normal),
    ),
  );
}

String _day(DateTime d) {
  final local = d.toLocal();
  return '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
}

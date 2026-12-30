import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../core/utils/format.dart';

/// Builds a farmer's monthly slip as a PDF, in the same layout as the Excel
/// slips: every day's morning and evening litres, the totals, the rate,
/// advances taken off, and the amount to pay.
class SlipPdf {
  static Future<Uint8List> build(Map<String, dynamic> s) async {
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Nunito-400.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Nunito-800.ttf'));
    final green = PdfColor.fromInt(0xFF1B7F4C);
    final grey = PdfColor.fromInt(0xFF52606D);
    final year = s['year'] as int;
    final month = s['month'] as int;

    String cell(Object? v) => v == null ? '-' : litresNumber(v);
    final days = (s['days'] as List).cast<Map>();
    final segments = (s['segments'] as List).cast<Map>();
    final advances = (s['advances'] as List).cast<Map>();

    pw.Widget line(String label, String value, {bool strong = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(label, style: pw.TextStyle(font: strong ? bold : regular, fontSize: strong ? 13 : 11)),
              pw.Text(value, style: pw.TextStyle(font: bold, fontSize: strong ? 13 : 11)),
            ],
          ),
        );

    final doc = pw.Document(title: '${s['farmer_name']} - ${monthName(year, month)}');
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(48, 40, 48, 40),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text('SMART DAIRIES', style: pw.TextStyle(font: bold, fontSize: 10, color: green, letterSpacing: 1.5)),
            pw.SizedBox(height: 4),
            pw.Text((s['farmer_name'] as String).toUpperCase(), style: pw.TextStyle(font: bold, fontSize: 22)),
            pw.Text(monthName(year, month), style: pw.TextStyle(font: regular, fontSize: 12, color: grey)),
            pw.SizedBox(height: 12),
            pw.TableHelper.fromTextArray(
              headers: ['DAY', 'MORNING', 'EVENING'],
              data: [
                for (final d in days)
                  [DateFormat('d/M/yyyy').format(DateTime.parse(d['day'])), cell(d['morning']), cell(d['evening'])],
              ],
              headerStyle: pw.TextStyle(font: bold, fontSize: 9, color: PdfColors.white),
              headerDecoration: pw.BoxDecoration(color: green),
              cellStyle: pw.TextStyle(font: regular, fontSize: 8.5),
              cellAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight},
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 1.6),
              border: pw.TableBorder.all(color: PdfColor.fromInt(0xFFE7E2D8), width: 0.5),
            ),
            pw.SizedBox(height: 10),
            line('Litres (morning / evening)', '${litresNumber(s['morning_litres'])} / ${litresNumber(s['evening_litres'])}'),
            line('Total litres', litres(s['total_litres']), strong: true),
            for (final seg in segments)
              line(
                segments.length > 1
                    ? '${shortDay(DateTime.parse(seg['start']))} - ${shortDay(DateTime.parse(seg['end']))}: '
                        '${litres(seg['litres'])} x ${litresNumber(seg['rate'])}'
                    : '${litres(seg['litres'])} x ${litresNumber(seg['rate'])}',
                ksh(seg['amount']),
              ),
            for (final a in advances)
              line('Advance ${shortDay(DateTime.parse(a['day']))}${a['note'] != null ? ' (${a['note']})' : ''}',
                  '- ${ksh(a['amount'])}'),
            if (numOf(s['brought_forward']) > 0)
              line('Balance from last month', '- ${ksh(s['brought_forward'])}'),
            pw.Divider(color: grey, thickness: 0.6),
            line('AMOUNT TO PAY', ksh(s['amount_to_pay']), strong: true),
            if (numOf(s['carried_forward']) > 0)
              line('Carried to next month', ksh(s['carried_forward'])),
          ],
        ),
      ),
    );
    return doc.save();
  }

  /// Opens the phone's share menu (WhatsApp, etc.) with the slip attached.
  static Future<void> share(Map<String, dynamic> statement) async {
    final bytes = await build(statement);
    final name = '${statement['farmer_name']} - ${monthName(statement['year'], statement['month'])}';
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: '$name.pdf')],
        fileNameOverrides: ['$name.pdf'],
        text: '$name: ${ksh(statement['amount_to_pay'])}',
      ),
    );
  }
}

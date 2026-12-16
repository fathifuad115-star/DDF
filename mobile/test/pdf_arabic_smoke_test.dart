import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Arabic and mixed-direction statement content generates a PDF', () async {
    final regular = MultilingualFont(
      await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf'),
    );
    final bold = MultilingualFont(
      await rootBundle.load('assets/fonts/NotoNaskhArabic-Bold.ttf'),
    );
    final document = pw.Document(
      theme: MultilingualTheme.withFonts(base: regular, bold: bold),
    );
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (_) => [
          MlText('كشف حساب الزبون — Fathi 2026'),
          MlTableHelper.fromTextArray(
            headers: const ['Date', 'Activity and items', 'Amount'],
            data: [
              ['2026-12-16', 'دين — بضاعة A12 × 2', '− ١٢٫٥٠ ₪'],
              for (var index = 0; index < 60; index++)
                [
                  '2026-12-${(index % 28 + 1).toString().padLeft(2, '0')}',
                  'دفعة نقدية — Reference TX-${index + 1}',
                  '+ 25.00 ₪',
                ],
            ],
            tableDirection: pw.TextDirection.ltr,
            headerDirection: pw.TextDirection.ltr,
          ),
        ],
      ),
    );

    final bytes = await document.save();
    expect(latin1.decode(bytes.take(5).toList()), '%PDF-');
    expect(bytes.length, greaterThan(10_000));
  });
}

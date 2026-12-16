import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_multilingual/pdf_multilingual.dart';
import 'package:printing/printing.dart';
import 'package:flutter/services.dart';

import '../application/app_controller.dart';
import '../domain/entities/money.dart';

final class PdfReports {
  PdfReports._();

  static Future<MultilingualFont>? _regularFont;
  static Future<MultilingualFont>? _boldFont;

  static Future<MultilingualFont> get _arabicFont => _regularFont ??=
      rootBundle
          .load('assets/fonts/NotoNaskhArabic-Regular.ttf')
          .then((data) => MultilingualFont(data));

  static Future<MultilingualFont> get _arabicBoldFont => _boldFont ??=
      rootBundle
          .load('assets/fonts/NotoNaskhArabic-Bold.ttf')
          .then((data) => MultilingualFont(data));

  static Future<void> printCustomer(
    AppController controller,
    Map<String, dynamic> customer,
  ) async {
    final id = customer['id'];
    final entries = controller.transactions
        .where((row) => row['customer_id'] == id && row['voided'] != true)
        .toList()
      ..sort((a, b) => (DateTime.tryParse(a['occurred_at'] as String? ?? '') ?? DateTime(2000))
          .compareTo(DateTime.tryParse(b['occurred_at'] as String? ?? '') ?? DateTime(2000)));
    final lines = <List<String>>[];
    var balance = Money.fromDecimal((customer['opening_balance'] as num?) ?? 0);
    lines.add(['Opening balance', '', balance.format()]);
    for (final entry in entries) {
      final amount = Money.fromDecimal(entry['amount'] as num);
      balance = entry['type'] == 'payment' ? balance - amount : balance + amount;
      final saleLines = controller.saleItems
          .where((item) => item['transaction_id'] == entry['id'])
          .map((item) => '${item['product_name']} × ${item['quantity']}')
          .join(', ');
      final type = entry['type'] == 'payment' ? 'Payment' : 'Debt';
      final date = DateTime.tryParse(entry['occurred_at'] as String? ?? '')
          ?.toLocal()
          .toString()
          .split('.').first ?? '';
      lines.add([
        date,
        [type, if (saleLines.isNotEmpty) saleLines, if ((entry['description'] as String? ?? '').isNotEmpty) entry['description']].join(' · '),
        '${entry['type'] == 'payment' ? '−' : '+'}${amount.format()}',
      ]);
    }
    final document = await _document(
      title: 'Customer Statement',
      subtitle: '${customer['name']}  ·  ${DateTime.now().toLocal().toString().split('.').first}',
      summary: [('Current balance', balance.format())],
      tableHeaders: const ['Date', 'Activity and items', 'Amount'],
      tableRows: lines,
    );
    await Printing.layoutPdf(
      name: 'raseed-customer-statement.pdf',
      onLayout: (_) => document.save(),
    );
  }

  static Future<void> printDashboard(AppController controller) async {
    final lowStock = controller.products
        .where((product) => product['active'] != false &&
            ((product['qty_on_hand'] as num?) ?? 0) <= ((product['reorder_level'] as num?) ?? 0))
        .map((product) => [
              '${product['name']}',
              '${product['qty_on_hand']} ${product['unit'] ?? 'pcs'}',
              Money.fromDecimal((product['cost_price'] as num?) ?? 0).format(),
            ])
        .toList();
    final document = await _document(
      title: 'Daily Business Report',
      subtitle: '${controller.settings['store_name'] ?? 'RASEED'}  ·  ${DateTime.now().toLocal().toString().split('.').first}',
      summary: [
        ('Working capital', controller.workingCapital.format()),
        ('Cash available', controller.cashBalance.format()),
        ('Inventory at cost', controller.inventoryValue.format()),
        ('Customer receivables', controller.receivables.format()),
        ("Today's sales", controller.todaySales.format()),
        ("Today's expenses", controller.todayExpenses.format()),
      ],
      tableHeaders: const ['Low stock item', 'On hand', 'Unit cost'],
      tableRows: lowStock.isEmpty ? const [['No items need restocking', '—', '—']] : lowStock,
    );
    await Printing.layoutPdf(
      name: 'raseed-daily-report.pdf',
      onLayout: (_) => document.save(),
    );
  }

  static Future<pw.Document> _document({
    required String title,
    required String subtitle,
    required List<(String, String)> summary,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
  }) async {
    final font = await _arabicFont;
    final boldFont = await _arabicBoldFont;
    final document = pw.Document(
      theme: MultilingualTheme.withFonts(base: font, bold: boldFont),
    );
    document.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      footer: (context) => pw.Container(
        alignment: pw.Alignment.center,
        margin: const pw.EdgeInsets.only(top: 16),
        child: MlText('RASEED  ·  ${context.pageNumber}', style: const pw.TextStyle(color: PdfColors.grey600, fontSize: 9)),
      ),
      build: (context) => [
        MlText(title, style: pw.TextStyle(fontSize: 23, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#0B1220'))),
        pw.SizedBox(height: 5),
        MlText(subtitle, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
        pw.SizedBox(height: 18),
        pw.Wrap(spacing: 10, runSpacing: 10, children: [
          for (final (label, value) in summary)
            pw.Container(
              width: 245,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(color: PdfColor.fromHex('#FFF5DD'), borderRadius: pw.BorderRadius.circular(8)),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                MlText(label, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                pw.SizedBox(height: 4),
                MlText(value, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
              ]),
            ),
        ]),
        pw.SizedBox(height: 22),
        MlTableHelper.fromTextArray(
          headers: tableHeaders,
          data: tableRows,
          headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold),
          headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#0B1220')),
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
          border: pw.TableBorder.all(color: PdfColors.grey300, width: .5),
          tableDirection: pw.TextDirection.ltr,
        ),
      ],
    ));
    return document;
  }
}

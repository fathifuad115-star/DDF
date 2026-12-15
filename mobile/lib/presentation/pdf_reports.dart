import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../application/app_controller.dart';
import '../domain/entities/money.dart';

final class PdfReports {
  PdfReports._();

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
    final document = _document(
      title: 'Customer Statement',
      subtitle: '${customer['name']}  ·  ${DateTime.now().toLocal().toString().split('.').first}',
      summary: [('Current balance', balance.format())],
      tableHeaders: const ['Date', 'Activity and items', 'Amount'],
      tableRows: lines,
    );
    await Printing.layoutPdf(
      name: 'daftari-customer-statement.pdf',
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
    final document = _document(
      title: 'Daily Business Report',
      subtitle: '${controller.settings['store_name'] ?? 'Daftari'}  ·  ${DateTime.now().toLocal().toString().split('.').first}',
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
      name: 'daftari-daily-report.pdf',
      onLayout: (_) => document.save(),
    );
  }

  static pw.Document _document({
    required String title,
    required String subtitle,
    required List<(String, String)> summary,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
  }) {
    final document = pw.Document();
    document.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      footer: (context) => pw.Container(
        alignment: pw.Alignment.center,
        margin: const pw.EdgeInsets.only(top: 16),
        child: pw.Text('Daftari  ·  ${context.pageNumber}', style: const pw.TextStyle(color: PdfColors.grey600, fontSize: 9)),
      ),
      build: (context) => [
        pw.Text(title, style: pw.TextStyle(fontSize: 23, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#137C6E'))),
        pw.SizedBox(height: 5),
        pw.Text(subtitle, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
        pw.SizedBox(height: 18),
        pw.Wrap(spacing: 10, runSpacing: 10, children: [
          for (final (label, value) in summary)
            pw.Container(
              width: 245,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(color: PdfColor.fromHex('#F0F6F4'), borderRadius: pw.BorderRadius.circular(8)),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(label, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                pw.SizedBox(height: 4),
                pw.Text(value, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
              ]),
            ),
        ]),
        pw.SizedBox(height: 22),
        pw.TableHelper.fromTextArray(
          headers: tableHeaders,
          data: tableRows,
          headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold),
          headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#137C6E')),
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
          border: pw.TableBorder.all(color: PdfColors.grey300, width: .5),
        ),
      ],
    ));
    return document;
  }
}

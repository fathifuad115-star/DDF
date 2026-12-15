import 'package:daftari_mobile/domain/entities/ledger_calculator.dart';
import 'package:daftari_mobile/domain/entities/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money', () {
    test('parses Arabic numerals and formats exact agorot', () {
      expect(Money.parse('١٬٢٣٤٫٥٠').minorUnits, 123450);
      expect(() => Money.parse('₪ 1.25'), throwsFormatException);
      expect(Money.fromDecimal(12.3).format(), '₪ 12.30');
    });

    test('rejects invalid precision and negative input', () {
      expect(() => Money.parse('1.234'), throwsFormatException);
      expect(() => Money.parse('-1'), throwsFormatException);
    });
  });

  test('customer balances ignore voided entries and subtract payments', () {
    final balance = customerBalance(
      openingBalance: 10,
      transactions: [
        {'type': 'debt', 'amount': 3.25},
        {'type': 'payment', 'amount': 2.10},
        {'type': 'debt', 'amount': 50, 'voided': true},
      ],
    );
    expect(balance.minorUnits, 1115);
  });

  test('sale totals round each line to a whole agorot', () {
    expect(
      saleTotal([
        (price: Money.fromDecimal(2.50), quantity: 3),
        (price: Money.fromDecimal(0.35), quantity: 2),
      ]).minorUnits,
      820,
    );
    expect(
      () => saleTotal([(price: Money.fromDecimal(1), quantity: 0)]),
      throwsFormatException,
    );
  });
}

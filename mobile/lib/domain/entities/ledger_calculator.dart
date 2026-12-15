import 'money.dart';

/// Legacy debt entries remain compatible with the existing Supabase ledger.
Money customerBalance({
  required num openingBalance,
  required Iterable<Map<String, dynamic>> transactions,
}) {
  var balance = Money.fromDecimal(openingBalance);
  for (final entry in transactions) {
    if (entry['voided'] == true) continue;
    final amount = Money.fromDecimal(entry['amount'] as num);
    balance = entry['type'] == 'payment' ? balance - amount : balance + amount;
  }
  return balance;
}

Money saleTotal(Iterable<({Money price, num quantity})> lines) {
  var total = const Money.zero();
  for (final line in lines) {
    if (line.quantity <= 0) {
      throw const FormatException('Item quantity must be greater than zero.');
    }
    total += line.price.timesQuantity(line.quantity);
  }
  return total;
}

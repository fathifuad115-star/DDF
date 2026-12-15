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

/// Derives available cash only from recorded ledger activity.
/// Legacy opening-cash preferences are deliberately excluded.
Money calculateCashBalance({
  required Iterable<Map<String, dynamic>> transactions,
  required Iterable<Map<String, dynamic>> movements,
  required Iterable<Map<String, dynamic>> expenses,
  required Iterable<Map<String, dynamic>> transfers,
}) {
  var cash = const Money.zero();
  for (final entry in transactions) {
    if (entry['type'] == 'payment' && entry['voided'] != true) {
      cash += Money.fromDecimal(entry['amount'] as num);
    }
  }
  for (final movement in movements) {
    if (movement['movement_type'] == 'purchase') {
      cash -= Money.fromDecimal(movement['unit_cost'] as num)
          .timesQuantity(movement['quantity'] as num);
    }
  }
  for (final expense in expenses) {
    cash -= Money.fromDecimal(expense['amount'] as num);
  }
  for (final transfer in transfers) {
    if (transfer['voided'] != true) {
      cash += Money.fromDecimal(transfer['amount'] as num);
    }
  }
  return cash;
}

/// Exact money value stored as the smallest currency unit (agorot).
final class Money implements Comparable<Money> {
  const Money._(this.minorUnits);

  const Money.zero() : minorUnits = 0;

  final int minorUnits;
  num get value => minorUnits / 100;

  factory Money.fromDecimal(num value) =>
      Money._((value * 100).round());

  factory Money.parse(String raw) {
    final normalized = raw
        .trim()
        .replaceAllMapped(RegExp('[٠-٩]'), (match) =>
            '٠١٢٣٤٥٦٧٨٩'.indexOf(match.group(0)!).toString())
        .replaceAll('٫', '.')
        .replaceAll('٬', '');
    if (!RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(normalized)) {
      throw const FormatException('Enter a valid amount with up to two decimals.');
    }
    final parts = normalized.split('.');
    final whole = int.parse(parts.first);
    final fraction = parts.length == 1
        ? 0
        : int.parse(parts[1].padRight(2, '0'));
    return Money._(whole * 100 + fraction);
  }

  Money operator +(Money other) => Money._(minorUnits + other.minorUnits);
  Money operator -(Money other) => Money._(minorUnits - other.minorUnits);
  Money timesQuantity(num quantity) =>
      Money._((minorUnits * quantity).round());

  bool get isNegative => minorUnits < 0;
  bool get isZero => minorUnits == 0;

  String get decimal =>
      '${minorUnits ~/ 100}.${(minorUnits.abs() % 100).toString().padLeft(2, '0')}';

  String format({String symbol = '₪'}) {
    final absolute = minorUnits.abs();
    final whole = (absolute ~/ 100).toString();
    final grouped = whole.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '${minorUnits < 0 ? '-' : ''}$symbol $grouped.${(absolute % 100).toString().padLeft(2, '0')}';
  }

  @override
  int compareTo(Money other) => minorUnits.compareTo(other.minorUnits);

  @override
  bool operator ==(Object other) =>
      other is Money && other.minorUnits == minorUnits;

  @override
  int get hashCode => minorUnits.hashCode;
}

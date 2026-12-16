import 'package:daftari_mobile/application/use_cases/ledger_use_cases.dart';
import 'package:daftari_mobile/domain/entities/money.dart';
import 'package:daftari_mobile/domain/repositories/ledger_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late _MemoryRepository repository;
  late LedgerUseCases useCases;

  setUp(() {
    repository = _MemoryRepository();
    useCases = LedgerUseCases(repository);
  });

  test('new customer is committed locally and queued for sync', () async {
    await useCases.addCustomer(
      owner: 'owner-1',
      name: '  Samir  ',
      openingBalance: Money.parse('12.30'),
    );

    final rows = await repository.list('owner-1', 'customers');
    expect(rows.single['name'], 'Samir');
    expect(rows.single['opening_balance'], 12.3);
    expect(repository.operations.single.operation, 'upsert_customer');
  });

  test('manual debt preserves the existing ledger and queues a debt entry', () async {
    await useCases.recordDebt(
      owner: 'owner-1',
      customerId: 'customer-1',
      amount: Money.parse('8.75'),
      description: 'Notebook',
    );
    final row = (await repository.list('owner-1', 'transactions')).single;
    expect(row['type'], 'debt');
    expect(row['amount'], 8.75);
    expect(row['description'], 'Notebook');
    expect(repository.operations.single.operation, 'upsert_transaction');
  });

  test('incoming transfer is recorded in a separate synced ledger', () async {
    await useCases.recordTransfer(
      owner: 'owner-1',
      sender: 'Sender',
      phone: '0590000000',
      amount: Money.parse('25'),
      note: 'Transfer',
    );
    final row = (await repository.list('owner-1', 'transfers')).single;
    expect(row['sender_name'], 'Sender');
    expect(row['amount'], 25);
    expect(row['voided'], false);
    expect(repository.operations.single.operation, 'upsert_transfer');
  });

  test('sale commits transaction, line items, stock and one atomic RPC', () async {
    final product = {
      'id': 'product-1',
      'name': 'Rice',
      'qty_on_hand': 8,
      'sale_price': 2.50,
      'cost_price': 1.25,
    };

    await useCases.sellToCustomer(
      owner: 'owner-1',
      customerId: 'customer-1',
      lines: [(product: product, quantity: 3)],
    );

    expect((await repository.list('owner-1', 'products')).single['qty_on_hand'], 5);
    expect((await repository.list('owner-1', 'transactions')).single['amount'], 7.5);
    expect((await repository.list('owner-1', 'sale_items')).single['quantity'], 3);
    expect(repository.operations.single.operation, 'create_customer_sale');
  });

  test('itemized debt combines optional amount, date, note and stock atomically', () async {
    final product = {
      'id': 'product-1',
      'name': 'Rice',
      'qty_on_hand': 8,
      'sale_price': 2.50,
      'cost_price': 1.25,
    };
    final occurredAt = DateTime(2026, 12, 14, 9);

    await useCases.recordDebtWithItems(
      owner: 'owner-1',
      customerId: 'customer-1',
      additionalAmount: Money.parse('3'),
      lines: [(product: product, quantity: 2)],
      description: 'Groceries',
      occurredAt: occurredAt,
    );

    final transaction = (await repository.list('owner-1', 'transactions')).single;
    expect(transaction['amount'], 8.0);
    expect(transaction['description'], 'Groceries');
    expect(transaction['occurred_at'], occurredAt.toUtc().toIso8601String());
    expect((await repository.list('owner-1', 'products')).single['qty_on_hand'], 6);
    expect((await repository.list('owner-1', 'sale_items')).single['quantity'], 2);
    expect(repository.operations.single.operation, 'create_customer_debt');
  });

  test('itemized debt aggregates repeated product lines before updating local stock', () async {
    final product = {
      'id': 'product-1',
      'name': 'Rice',
      'qty_on_hand': 6,
      'sale_price': 2.50,
      'cost_price': 1.25,
    };

    await useCases.recordDebtWithItems(
      owner: 'owner-1',
      customerId: 'customer-1',
      additionalAmount: Money.parse('1'),
      lines: [
        (product: product, quantity: 2),
        (product: product, quantity: 1),
      ],
    );

    expect((await repository.list('owner-1', 'products')).single['qty_on_hand'], 3);
    expect((await repository.list('owner-1', 'transactions')).single['amount'], 8.5);
    expect((await repository.list('owner-1', 'sale_items')).single['quantity'], 3);
    expect((await repository.list('owner-1', 'inventory_movements')).single['quantity'], 3);
    expect(
      repository.operations.single.payload['p_items'],
      [{'product_id': 'product-1', 'quantity': 3}],
    );
  });

  test('customer sale aggregates repeated product lines and rejects aggregate overselling', () async {
    final product = {
      'id': 'product-1',
      'name': 'Rice',
      'qty_on_hand': 6,
      'sale_price': 2.50,
      'cost_price': 1.25,
    };

    await useCases.sellToCustomer(
      owner: 'owner-1',
      customerId: 'customer-1',
      lines: [
        (product: product, quantity: 2),
        (product: product, quantity: 2),
      ],
    );

    expect((await repository.list('owner-1', 'products')).single['qty_on_hand'], 2);
    expect((await repository.list('owner-1', 'transactions')).single['amount'], 10);
    expect((await repository.list('owner-1', 'sale_items')).single['quantity'], 4);
    expect((await repository.list('owner-1', 'inventory_movements')).single['quantity'], 4);
    expect(repository.operations.single.payload['p_items'], [
      {'product_id': 'product-1', 'quantity': 4},
    ]);

    await expectLater(
      useCases.sellToCustomer(
        owner: 'owner-1',
        customerId: 'customer-1',
        lines: [
          (product: {...product, 'qty_on_hand': 3}, quantity: 2),
          (product: {...product, 'qty_on_hand': 3}, quantity: 2),
        ],
      ),
      throwsFormatException,
    );
    expect(repository.operations, hasLength(1));
  });

  test('sale exceeding locally available stock fails without writing', () async {
    await expectLater(
      useCases.sellToCustomer(
        owner: 'owner-1',
        customerId: 'customer-1',
        lines: [
          (
            product: {
              'id': 'product-1',
              'name': 'Rice',
              'qty_on_hand': 1,
              'sale_price': 2,
              'cost_price': 1,
            },
            quantity: 2,
          ),
        ],
      ),
      throwsFormatException,
    );
    expect(repository.operations, isEmpty);
  });

  test('voiding a sale restores local stock and preserves its history', () async {
    final product = {
      'id': 'product-1',
      'name': 'Rice',
      'qty_on_hand': 8,
      'sale_price': 2.50,
      'cost_price': 1.25,
    };
    await repository.commit(
      owner: 'owner-1',
      rows: [(entity: 'products', row: product)],
    );
    await useCases.sellToCustomer(
      owner: 'owner-1',
      customerId: 'customer-1',
      lines: [(product: product, quantity: 3)],
    );
    final transaction = (await repository.list('owner-1', 'transactions')).single;

    await useCases.voidTransaction(
      owner: 'owner-1',
      transaction: transaction,
      reason: 'Entered twice',
    );

    expect((await repository.list('owner-1', 'products')).single['qty_on_hand'], 8);
    expect((await repository.list('owner-1', 'transactions')).single['voided'], true);
    expect(repository.operations.last.operation, 'upsert_transaction');
  });
}

final class _MemoryRepository implements LedgerRepository {
  final Map<String, Map<String, Map<String, dynamic>>> data = {};
  final List<({String operation, Map<String, dynamic> payload})> operations = [];

  @override
  Future<void> commit({
    required String owner,
    required List<({String entity, Map<String, dynamic> row})> rows,
    ({String operation, Map<String, dynamic> payload})? operation,
  }) async {
    for (final item in rows) {
      (data[item.entity] ??= {})[item.row['id'] as String] = {
        ...item.row,
        'owner': owner,
      };
    }
    if (operation case final value?) operations.add(value);
  }

  @override
  Future<Map<String, dynamic>?> get(String owner, String entity, String id) async =>
      data[entity]?[id];

  @override
  Future<List<Map<String, dynamic>>> list(String owner, String entity) async =>
      (data[entity]?.values ?? const <Map<String, dynamic>>[]).toList();

  @override
  Future<int> pendingCount(String owner) async => operations.length;

  @override
  Future<void> synchronize(String owner) async {}

  @override
  Future<String> uploadImage({
    required String owner,
    required String id,
    required String filePath,
  }) async =>
      'https://example.invalid/$id.jpg';
}

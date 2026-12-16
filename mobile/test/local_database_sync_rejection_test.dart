import 'dart:io';

import 'package:daftari_mobile/infrastructure/local/local_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart' show databaseFactory;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

void main() {
  late Directory temporaryDirectory;
  late LocalDatabase local;

  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });

  setUp(() async {
    temporaryDirectory =
        await Directory.systemTemp.createTemp('raseed-sync-rejection-');
    local = LocalDatabase(
      databasePath: path.join(temporaryDirectory.path, 'test.db'),
    );
  });

  tearDown(() async {
    await (await local.database).close();
    await temporaryDirectory.delete(recursive: true);
  });

  test('rejection atomically restores remote rows and preserves later work', () async {
    const owner = 'owner-test';
    final rejectedPayload = {
      'p_transaction_id': 'tx-rejected',
      'p_customer_id': 'customer-1',
      'p_items': [
        {'product_id': 'product-1', 'quantity': 2},
      ],
    };
    await local.commit(
      owner: owner,
      rows: [
        (
          entity: 'transactions',
          row: {'id': 'tx-rejected', 'amount': 18},
        ),
        (
          entity: 'products',
          row: {'id': 'product-1', 'qty_on_hand': 0},
        ),
      ],
      operation: (
        operation: 'create_customer_sale',
        payload: rejectedPayload,
      ),
    );
    await local.commit(
      owner: owner,
      rows: [
        (
          entity: 'products',
          row: {'id': 'product-2', 'qty_on_hand': 3},
        ),
      ],
      operation: (
        operation: 'upsert_product',
        payload: {'id': 'product-2'},
      ),
    );

    final rejected = (await local.pending(owner)).first;
    await local.rejectPending(
      owner: owner,
      sequence: rejected.sequence,
      operation: rejected.operation,
      operationPayload: rejected.payload,
      userMessage: 'راجع كمية المخزون.',
      authoritativeSnapshot: {
        'customers': [],
        'transactions': [],
        'products': [
          {'id': 'product-1', 'qty_on_hand': 4},
        ],
        'inventory_movements': [],
        'sale_items': [],
        'expenses': [],
        'transfers': [],
        'store_settings': [],
      },
    );

    expect(await local.record(owner, 'transactions', 'tx-rejected'), isNull);
    expect(await local.record(owner, 'products', 'product-1'), {
      'id': 'product-1',
      'owner': owner,
      'qty_on_hand': 4,
    });
    expect(await local.record(owner, 'products', 'product-2'), {
      'id': 'product-2',
      'owner': owner,
      'qty_on_hand': 3,
    });
    expect(await local.pendingCount(owner), 1);
    expect(await local.unresolvedConflictCount(owner), 1);
    expect((await local.syncConflicts(owner)).single['operation_payload'],
        rejectedPayload);

    final remaining = (await local.pending(owner)).single;
    expect(remaining.operation, 'upsert_product');
  });
}

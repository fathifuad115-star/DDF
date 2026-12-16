import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/ledger_calculator.dart';
import '../../domain/entities/money.dart';
import '../../domain/repositories/ledger_repository.dart';

final class LedgerUseCases {
  LedgerUseCases(this.repository, {Uuid? uuid, Random? random})
      : _uuid = uuid ?? const Uuid(),
        _random = random ?? Random.secure();

  final LedgerRepository repository;
  final Uuid _uuid;
  final Random _random;

  List<({Map<String, dynamic> product, num quantity})> _aggregateLines(
    List<({Map<String, dynamic> product, num quantity})> lines,
  ) {
    final byProduct = <String, ({Map<String, dynamic> product, num quantity})>{};
    for (final line in lines) {
      if (line.quantity <= 0) {
        throw const FormatException('Item quantity must be greater than zero.');
      }
      final id = line.product['id'];
      if (id is! String || id.isEmpty) {
        throw const FormatException('A selected item is missing its product ID.');
      }
      final existing = byProduct[id];
      byProduct[id] = (
        product: existing?.product ?? line.product,
        quantity: (existing?.quantity ?? 0) + line.quantity,
      );
    }
    return byProduct.values.toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> customers(String owner) async =>
      (await repository.list(owner, 'customers'))
          .where((row) => row['deleted'] != true)
          .toList(growable: false);

  Future<List<Map<String, dynamic>>> products(String owner) async =>
      (await repository.list(owner, 'products'))
          .where((row) => row['active'] != false)
          .toList(growable: false);

  Future<void> addCustomer({
    required String owner,
    required String name,
    String phone = '',
    Money openingBalance = const Money.zero(),
  }) async {
    final normalized = name.trim();
    if (normalized.isEmpty) throw const FormatException('Customer name is required.');
    final id = _uuid.v4();
    final row = {
      'id': id,
      'owner': owner,
      'name': normalized,
      'phone': phone.trim(),
      'opening_balance': openingBalance.value,
      'deleted': false,
    };
    await repository.commit(
      owner: owner,
      rows: [(entity: 'customers', row: row)],
      operation: (operation: 'upsert_customer', payload: row),
    );
  }

  Future<void> editCustomer({
    required String owner,
    required Map<String, dynamic> customer,
    required String name,
    required String phone,
  }) async {
    if (name.trim().isEmpty) throw const FormatException('Customer name is required.');
    final updated = {...customer, 'name': name.trim(), 'phone': phone.trim()};
    await repository.commit(
      owner: owner,
      rows: [(entity: 'customers', row: updated)],
      operation: (operation: 'upsert_customer', payload: updated),
    );
  }

  Future<void> deleteCustomer({
    required String owner,
    required Map<String, dynamic> customer,
  }) async {
    final updated = {...customer, 'deleted': true};
    await repository.commit(
      owner: owner,
      rows: [(entity: 'customers', row: updated)],
      operation: (operation: 'upsert_customer', payload: updated),
    );
  }

  Future<void> recordPayment({
    required String owner,
    required String customerId,
    required Money amount,
    String description = '',
  }) async {
    if (amount.minorUnits <= 0) throw const FormatException('Payment must be positive.');
    final row = {
      'id': _uuid.v4(),
      'owner': owner,
      'customer_id': customerId,
      'type': 'payment',
      'amount': amount.value,
      'description': description.trim(),
      'occurred_at': DateTime.now().toUtc().toIso8601String(),
      'voided': false,
    };
    await repository.commit(
      owner: owner,
      rows: [(entity: 'transactions', row: row)],
      operation: (operation: 'upsert_transaction', payload: row),
    );
  }

  Future<void> recordDebt({
    required String owner,
    required String customerId,
    required Money amount,
    String description = '',
    DateTime? occurredAt,
  }) async {
    if (amount.minorUnits <= 0) throw const FormatException('Debt must be positive.');
    final row = {
      'id': _uuid.v4(),
      'owner': owner,
      'customer_id': customerId,
      'type': 'debt',
      'amount': amount.value,
      'description': description.trim(),
      'occurred_at': (occurredAt ?? DateTime.now()).toUtc().toIso8601String(),
      'voided': false,
    };
    await repository.commit(
      owner: owner,
      rows: [(entity: 'transactions', row: row)],
      operation: (operation: 'upsert_transaction', payload: row),
    );
  }

  /// Records a debt with optional item lines as one atomic ledger transaction.
  /// [additionalAmount] covers any amount not represented by inventory items.
  Future<void> recordDebtWithItems({
    required String owner,
    required String customerId,
    required Money additionalAmount,
    required List<({Map<String, dynamic> product, num quantity})> lines,
    String description = '',
    DateTime? occurredAt,
  }) async {
    if (additionalAmount.isNegative) {
      throw const FormatException('Amount cannot be negative.');
    }
    if (lines.isEmpty) {
      return recordDebt(
        owner: owner,
        customerId: customerId,
        amount: additionalAmount,
        description: description,
        occurredAt: occurredAt,
      );
    }
    final items = _aggregateLines(lines);
    for (final line in items) {
      if (line.quantity <= 0 ||
          line.quantity > ((line.product['qty_on_hand'] as num?) ?? 0)) {
        throw FormatException('Insufficient stock for ${line.product['name']}.');
      }
    }
    final transactionId = _uuid.v4();
    final at = (occurredAt ?? DateTime.now()).toUtc().toIso8601String();
    final itemTotal = saleTotal([
      for (final line in items)
        (
          price: Money.fromDecimal(line.product['sale_price'] as num),
          quantity: line.quantity,
        ),
    ]);
    final total = itemTotal + additionalAmount;
    if (total.minorUnits <= 0) {
      throw const FormatException('Enter an amount or select at least one item.');
    }
    final descriptionText = description.trim().isEmpty
        ? (additionalAmount.minorUnits > 0 ? 'Debt and items' : 'Product sale')
        : description.trim();
    final transaction = {
      'id': transactionId,
      'owner': owner,
      'customer_id': customerId,
      'type': 'debt',
      'amount': total.value,
      'description': descriptionText,
      'occurred_at': at,
      'voided': false,
    };
    final localRows = <({String entity, Map<String, dynamic> row})>[
      (entity: 'transactions', row: transaction),
    ];
    final remoteLines = <Map<String, dynamic>>[];
    for (final line in items) {
      final product = line.product;
      final quantity = line.quantity;
      localRows.add((entity: 'sale_items', row: {
        'id': _uuid.v4(),
        'owner': owner,
        'transaction_id': transactionId,
        'product_id': product['id'],
        'product_name': product['name'],
        'quantity': quantity,
        'unit_price': product['sale_price'],
        'unit_cost': product['cost_price'],
        'created_at': at,
      }));
      localRows.add((entity: 'inventory_movements', row: {
        'id': _uuid.v4(),
        'owner': owner,
        'product_id': product['id'],
        'movement_type': 'sale',
        'quantity': quantity,
        'unit_cost': product['cost_price'],
        'note': descriptionText,
        'source_transaction_id': transactionId,
        'occurred_at': at,
        'created_at': at,
      }));
      localRows.add((entity: 'products', row: {
        ...product,
        'qty_on_hand': (product['qty_on_hand'] as num) - quantity,
      }));
      remoteLines.add({'product_id': product['id'], 'quantity': quantity});
    }
    await repository.commit(
      owner: owner,
      rows: localRows,
      operation: (
        operation: 'create_customer_debt',
        payload: {
          'p_transaction_id': transactionId,
          'p_customer_id': customerId,
          'p_items': remoteLines,
          'p_additional_amount': additionalAmount.value,
          'p_description': descriptionText,
          'p_occurred_at': at,
        },
      ),
    );
  }

  Future<void> recordTransfer({
    required String owner,
    required String sender,
    String phone = '',
    required Money amount,
    String note = '',
  }) async {
    if (sender.trim().isEmpty || amount.minorUnits <= 0) {
      throw const FormatException('Enter the sender name and a positive amount.');
    }
    final row = {
      'id': _uuid.v4(),
      'owner': owner,
      'sender_name': sender.trim(),
      'sender_phone': phone.trim(),
      'amount': amount.value,
      'note': note.trim(),
      'occurred_at': DateTime.now().toUtc().toIso8601String(),
      'voided': false,
    };
    await repository.commit(
      owner: owner,
      rows: [(entity: 'transfers', row: row)],
      operation: (operation: 'upsert_transfer', payload: row),
    );
  }

  Future<void> voidTransfer({
    required String owner,
    required Map<String, dynamic> transfer,
    required String reason,
  }) async {
    if (reason.trim().isEmpty) throw const FormatException('Add a reason before cancelling this transfer.');
    if (transfer['voided'] == true) return;
    final updated = {...transfer, 'voided': true, 'void_reason': reason.trim()};
    await repository.commit(
      owner: owner,
      rows: [(entity: 'transfers', row: updated)],
      operation: (operation: 'upsert_transfer', payload: updated),
    );
  }

  Future<String> addProduct({
    required String owner,
    required String name,
    required Money cost,
    required Money salePrice,
    required num openingStock,
    required num reorderLevel,
    String category = 'General',
    String unit = 'pcs',
    String? imageUrl,
  }) async {
    if (name.trim().isEmpty) throw const FormatException('Product name is required.');
    if (openingStock < 0 || reorderLevel < 0 || cost.isNegative || salePrice.isNegative) {
      throw const FormatException('Prices and quantities cannot be negative.');
    }
    final id = _uuid.v4();
    final row = {
      'id': id,
      'owner': owner,
      'name': name.trim(),
      'category': category.trim().isEmpty ? 'General' : category.trim(),
      'unit': unit.trim().isEmpty ? 'pcs' : unit.trim(),
      'image_url': imageUrl,
      'qty_on_hand': openingStock,
      'reorder_level': reorderLevel,
      'cost_price': cost.value,
      'sale_price': salePrice.value,
      'active': true,
    };
    await repository.commit(
      owner: owner,
      rows: [(entity: 'products', row: row)],
      operation: (operation: 'upsert_product', payload: row),
    );
    return id;
  }

  Future<void> editProduct({
    required String owner,
    required Map<String, dynamic> product,
    required String name,
    required String category,
    required String unit,
    required Money cost,
    required Money salePrice,
    required num reorderLevel,
  }) async {
    if (name.trim().isEmpty || cost.isNegative || salePrice.isNegative || reorderLevel < 0) {
      throw const FormatException('Check the product name, prices, and alert quantity.');
    }
    final updated = {
      ...product,
      'name': name.trim(),
      'category': category.trim().isEmpty ? 'General' : category.trim(),
      'unit': unit.trim().isEmpty ? 'pcs' : unit.trim(),
      'cost_price': cost.value,
      'sale_price': salePrice.value,
      'reorder_level': reorderLevel,
    };
    await repository.commit(
      owner: owner,
      rows: [(entity: 'products', row: updated)],
      operation: (operation: 'upsert_product', payload: updated),
    );
  }

  Future<void> saveProductImage({
    required String owner,
    required Map<String, dynamic> product,
    required String imageUrl,
  }) async {
    final updated = {...product, 'image_url': imageUrl};
    await repository.commit(
      owner: owner,
      rows: [(entity: 'products', row: updated)],
      operation: (operation: 'upsert_product', payload: updated),
    );
  }

  Future<void> archiveProduct({
    required String owner,
    required Map<String, dynamic> product,
  }) async {
    if (((product['qty_on_hand'] as num?) ?? 0) > 0) {
      throw const FormatException('Move or sell the remaining stock before archiving this item.');
    }
    final updated = {...product, 'active': false};
    await repository.commit(
      owner: owner,
      rows: [(entity: 'products', row: updated)],
      operation: (operation: 'upsert_product', payload: updated),
    );
  }

  Future<void> restock({
    required String owner,
    required Map<String, dynamic> product,
    required num quantity,
    required Money unitCost,
    String note = '',
  }) async {
    if (quantity <= 0 || unitCost.isNegative) {
      throw const FormatException('Enter a positive quantity and valid cost.');
    }
    final oldQuantity = (product['qty_on_hand'] as num?) ?? 0;
    final oldCost = Money.fromDecimal((product['cost_price'] as num?) ?? 0);
    final newQuantity = oldQuantity + quantity;
    final weightedCost = Money.fromDecimal(
      (oldQuantity * oldCost.minorUnits + quantity * unitCost.minorUnits) /
          newQuantity /
          100,
    );
    final movementId = _uuid.v4();
    final occurredAt = DateTime.now().toUtc().toIso8601String();
    final updated = {
      ...product,
      'qty_on_hand': newQuantity,
      'cost_price': weightedCost.value,
    };
    final movement = {
      'id': movementId,
      'owner': owner,
      'product_id': product['id'],
      'movement_type': 'purchase',
      'quantity': quantity,
      'unit_cost': unitCost.value,
      'note': note.trim(),
      'occurred_at': occurredAt,
    };
    await repository.commit(
      owner: owner,
      rows: [
        (entity: 'products', row: updated),
        (entity: 'inventory_movements', row: movement),
      ],
      operation: (
        operation: 'record_stock_purchase',
        payload: {
          'p_movement_id': movementId,
          'p_product_id': product['id'],
          'p_quantity': quantity,
          'p_unit_cost': unitCost.value,
          'p_note': note.trim(),
          'p_occurred_at': occurredAt,
        },
      ),
    );
  }

  Future<void> sellToCustomer({
    required String owner,
    required String customerId,
    required List<({Map<String, dynamic> product, num quantity})> lines,
    String note = '',
  }) async {
    if (lines.isEmpty) throw const FormatException('Add at least one item.');
    final items = _aggregateLines(lines);
    for (final line in items) {
      if (line.quantity <= 0 ||
          line.quantity > ((line.product['qty_on_hand'] as num?) ?? 0)) {
        throw FormatException('Insufficient stock for ${line.product['name']}.');
      }
    }
    final transactionId = _uuid.v4();
    final at = DateTime.now().toUtc().toIso8601String();
    final total = saleTotal([
      for (final line in items)
        (
          price: Money.fromDecimal(line.product['sale_price'] as num),
          quantity: line.quantity,
        ),
    ]);
    final transaction = {
      'id': transactionId,
      'owner': owner,
      'customer_id': customerId,
      'type': 'debt',
      'amount': total.value,
      'description': note.trim().isEmpty ? 'Product sale' : note.trim(),
      'occurred_at': at,
      'voided': false,
    };
    final localRows = <({String entity, Map<String, dynamic> row})>[
      (entity: 'transactions', row: transaction),
    ];
    final remoteLines = <Map<String, dynamic>>[];
    for (final line in items) {
      final product = line.product;
      final quantity = line.quantity;
      final itemId = _uuid.v4();
      final item = {
        'id': itemId,
        'owner': owner,
        'transaction_id': transactionId,
        'product_id': product['id'],
        'product_name': product['name'],
        'quantity': quantity,
        'unit_price': product['sale_price'],
        'unit_cost': product['cost_price'],
        'created_at': at,
      };
      localRows.add((entity: 'sale_items', row: item));
      localRows.add((entity: 'inventory_movements', row: {
        'id': _uuid.v4(),
        'owner': owner,
        'product_id': product['id'],
        'movement_type': 'sale',
        'quantity': quantity,
        'unit_cost': product['cost_price'],
        'note': note.trim().isEmpty ? 'Customer sale' : note.trim(),
        'source_transaction_id': transactionId,
        'occurred_at': at,
        'created_at': at,
      }));
      localRows.add((
        entity: 'products',
        row: {
          ...product,
          'qty_on_hand': (product['qty_on_hand'] as num) - quantity,
        },
      ));
      remoteLines.add({'product_id': product['id'], 'quantity': quantity});
    }
    await repository.commit(
      owner: owner,
      rows: localRows,
      operation: (
        operation: 'create_customer_sale',
        payload: {
          'p_transaction_id': transactionId,
          'p_customer_id': customerId,
          'p_items': remoteLines,
          'p_description': transaction['description'],
          'p_occurred_at': at,
        },
      ),
    );
  }

  Future<void> voidTransaction({
    required String owner,
    required Map<String, dynamic> transaction,
    required String reason,
  }) async {
    if (transaction['voided'] == true) return;
    if (reason.trim().isEmpty) {
      throw const FormatException('Add a reason before voiding this entry.');
    }
    final updated = {
      ...transaction,
      'voided': true,
      'void_reason': reason.trim(),
    };
    final rows = <({String entity, Map<String, dynamic> row})>[
      (entity: 'transactions', row: updated),
    ];
    final items = await repository.list(owner, 'sale_items');
    final products = await repository.list(owner, 'products');
    final saleItems = items.where((item) => item['transaction_id'] == transaction['id']);
    final quantities = <String, num>{};
    final saleByProduct = <String, Map<String, dynamic>>{};
    for (final item in saleItems) {
      final productId = item['product_id'] as String?;
      if (productId == null) continue;
      quantities.update(productId, (quantity) => quantity + (item['quantity'] as num),
          ifAbsent: () => item['quantity'] as num);
      saleByProduct[productId] = item;
    }
    for (final product in products) {
      final productId = product['id'] as String;
      final quantity = quantities[productId];
      if (quantity == null) continue;
      final item = saleByProduct[productId]!;
      rows.add((entity: 'products', row: {
        ...product,
        'qty_on_hand': ((product['qty_on_hand'] as num?) ?? 0) + quantity,
      }));
      rows.add((entity: 'inventory_movements', row: {
        'id': _uuid.v4(),
        'owner': owner,
        'product_id': productId,
        'movement_type': 'adjustment',
        'quantity': quantity,
        'unit_cost': item['unit_cost'],
        'source_transaction_id': transaction['id'],
        'note': 'Voided sale: ${reason.trim()}',
        'occurred_at': DateTime.now().toUtc().toIso8601String(),
      }));
    }
    await repository.commit(
      owner: owner,
      rows: rows,
      operation: (operation: 'upsert_transaction', payload: updated),
    );
  }

  Future<void> addExpense({
    required String owner,
    required String title,
    required String category,
    required Money amount,
  }) async {
    if (title.trim().isEmpty || amount.minorUnits <= 0) {
      throw const FormatException('Enter an expense name and positive amount.');
    }
    final row = {
      'id': _uuid.v4(),
      'owner': owner,
      'title': title.trim(),
      'category': category.trim().isEmpty ? 'General' : category.trim(),
      'amount': amount.value,
      'incurred_at': DateTime.now().toUtc().toIso8601String(),
    };
    await repository.commit(
      owner: owner,
      rows: [(entity: 'expenses', row: row)],
      operation: (operation: 'upsert_expense', payload: row),
    );
  }

  Future<void> saveSettings({
    required String owner,
    required String storeName,
    required String? backgroundUrl,
    required int brandColor,
  }) async {
    final row = {
      'id': owner,
      'owner': owner,
      'store_name': storeName.trim().isEmpty ? 'Daftari' : storeName.trim(),
      'background_url': backgroundUrl,
      'brand_color': brandColor.toRadixString(16).padLeft(8, '0'),
    };
    await repository.commit(
      owner: owner,
      rows: [(entity: 'store_settings', row: row)],
      operation: (operation: 'upsert_settings', payload: row),
    );
  }

  Future<String> customerShareLink({
    required String owner,
    required Map<String, dynamic> customer,
  }) async {
    var token = customer['share_token'] as String?;
    if (token == null || token.isEmpty) {
      token = List<int>.generate(32, (_) => _random.nextInt(256))
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join();
      final hash = sha256.convert(utf8.encode(token)).toString();
      final updated = {
        ...customer,
        'share_token': token,
        'token_hash': hash,
      };
      await repository.commit(
        owner: owner,
        rows: [(entity: 'customers', row: updated)],
        operation: (operation: 'upsert_customer', payload: updated),
      );
      await repository.synchronize(owner);
      if (await repository.pendingCount(owner) > 0) {
        throw StateError('تعذر تفعيل الرابط. تحقق من الاتصال ثم أعد المحاولة.');
      }
    }
    return 'https://fathifuad115-star.github.io/DDF/daftari/docs/#s=$token';
  }

  Future<void> revokeCustomerLink({
    required String owner,
    required Map<String, dynamic> customer,
  }) async {
    final updated = {...customer, 'share_token': null, 'token_hash': null};
    await repository.commit(
      owner: owner,
      rows: [(entity: 'customers', row: updated)],
      operation: (operation: 'upsert_customer', payload: updated),
    );
  }
}

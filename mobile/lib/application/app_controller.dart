import 'package:flutter/foundation.dart';

import '../domain/entities/ledger_calculator.dart';
import '../domain/entities/money.dart';
import '../domain/repositories/ledger_repository.dart';
import 'sync/sync_service.dart';
import 'use_cases/ledger_use_cases.dart';

final class AppController extends ChangeNotifier {
  AppController({
    required this.owner,
    required this.repository,
    required this.useCases,
    required this.sync,
  });

  final String owner;
  final LedgerRepository repository;
  final LedgerUseCases useCases;
  final SyncService sync;

  List<Map<String, dynamic>> customers = [];
  List<Map<String, dynamic>> transactions = [];
  List<Map<String, dynamic>> products = [];
  List<Map<String, dynamic>> movements = [];
  List<Map<String, dynamic>> saleItems = [];
  List<Map<String, dynamic>> expenses = [];
  Map<String, dynamic> settings = {};
  int pending = 0;
  bool loading = false;

  int get brandColorValue {
    final raw = settings['brand_color'] as String?;
    if (raw == null) return 0xff137c6e;
    final value = int.tryParse(raw, radix: 16);
    return value ?? 0xff137c6e;
  }

  Future<void> initialize() async {
    loading = true;
    notifyListeners();
    await repository.synchronize(owner);
    await reload();
    loading = false;
    notifyListeners();
  }

  Future<void> reload() async {
    customers = await repository.list(owner, 'customers');
    transactions = await repository.list(owner, 'transactions');
    products = await repository.list(owner, 'products');
    movements = await repository.list(owner, 'inventory_movements');
    saleItems = await repository.list(owner, 'sale_items');
    expenses = await repository.list(owner, 'expenses');
    final saved = await repository.list(owner, 'store_settings');
    settings = saved.isEmpty
        ? {
            'id': owner,
            'owner': owner,
            'store_name': 'دكانة أبو فتحي',
            'opening_cash': 0,
            'brand_color': 'ff137c6e',
          }
        : saved.first;
    pending = await repository.pendingCount(owner);
    notifyListeners();
  }

  Future<void> synchronize() async {
    await repository.synchronize(owner);
    await reload();
  }

  Money balanceFor(Map<String, dynamic> customer) => customerBalance(
        openingBalance: (customer['opening_balance'] as num?) ?? 0,
        transactions: transactions.where(
          (entry) => entry['customer_id'] == customer['id'],
        ),
      );

  Money get receivables {
    var total = const Money.zero();
    for (final customer in customers.where((c) => c['deleted'] != true)) {
      total += balanceFor(customer);
    }
    return total;
  }

  Money get inventoryValue {
    var total = const Money.zero();
    for (final product in products) {
      final quantity = (product['qty_on_hand'] as num?) ?? 0;
      final cost = Money.fromDecimal((product['cost_price'] as num?) ?? 0);
      total += cost.timesQuantity(quantity);
    }
    return total;
  }

  Money get cashBalance {
    var cash = Money.fromDecimal((settings['opening_cash'] as num?) ?? 0);
    for (final entry in transactions) {
      if (entry['type'] == 'payment' && entry['voided'] != true) {
        cash += Money.fromDecimal(entry['amount'] as num);
      }
    }
    for (final movement in movements.where((m) => m['movement_type'] == 'purchase')) {
      final quantity = movement['quantity'] as num;
      cash -= Money.fromDecimal(movement['unit_cost'] as num).timesQuantity(quantity);
    }
    for (final expense in expenses) {
      cash -= Money.fromDecimal(expense['amount'] as num);
    }
    return cash;
  }

  Money get workingCapital => cashBalance + inventoryValue + receivables;

  Money get todaySales {
    final today = DateTime.now();
    var total = const Money.zero();
    for (final item in saleItems) {
      final date = DateTime.tryParse(item['created_at'] as String? ?? '');
      if (date != null && date.year == today.year && date.month == today.month && date.day == today.day) {
        total += Money.fromDecimal(item['unit_price'] as num)
            .timesQuantity(item['quantity'] as num);
      }
    }
    return total;
  }

  Money get todayExpenses {
    final today = DateTime.now();
    var total = const Money.zero();
    for (final item in expenses) {
      final date = DateTime.tryParse(item['incurred_at'] as String? ?? '');
      if (date != null && date.year == today.year && date.month == today.month && date.day == today.day) {
        total += Money.fromDecimal(item['amount'] as num);
      }
    }
    return total;
  }

  Future<String> uploadImage(String id, String path) =>
      repository.uploadImage(
        owner: owner,
        id: id,
        filePath: path,
      );
}

import 'dart:async';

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
  }) {
    _syncStateListener = _handleSyncStateChange;
    sync.addListener(_syncStateListener);
  }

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
  List<Map<String, dynamic>> transfers = [];
  List<Map<String, dynamic>> syncConflicts = [];
  Map<String, dynamic> settings = {};
  int pending = 0;
  bool loading = false;
  bool _disposed = false;
  Future<void>? _syncRefresh;
  late final VoidCallback _syncStateListener;

  void _handleSyncStateChange() {
    if (_disposed) return;
    if (!sync.isSyncing && sync.takeReconciliationRefresh() && !loading) {
      unawaited(_refreshAfterSync());
      return;
    }
    if (!sync.isSyncing && sync.isSynchronized && !loading) {
      unawaited(_refreshAfterSync());
      return;
    }
    notifyListeners();
    unawaited(_refreshPendingCount());
  }

  Future<void> _refreshAfterSync() async {
    if (_syncRefresh case final refresh?) {
      await refresh;
      return;
    }
    final refresh = reload();
    _syncRefresh = refresh;
    try {
      await refresh;
    } finally {
      if (identical(_syncRefresh, refresh)) _syncRefresh = null;
    }
  }

  Future<void> _refreshPendingCount() async {
    try {
      final current = await repository.pendingCount(owner);
      if (_disposed) return;
      pending = current;
      notifyListeners();
    } catch (_) {
      // Keep the last known count if the local database is temporarily unavailable.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    sync.removeListener(_syncStateListener);
    super.dispose();
  }

  int get brandColorValue {
    final raw = settings['brand_color'] as String?;
    if (raw == null || raw.toLowerCase() == 'ff137c6e') return 0xff0b1220;
    final value = int.tryParse(raw, radix: 16);
    return value ?? 0xff0b1220;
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
    transfers = await repository.list(owner, 'transfers');
    syncConflicts = await repository.list(owner, 'sync_conflicts');
    final saved = await repository.list(owner, 'store_settings');
    settings = saved.isEmpty
        ? {
            'id': owner,
            'owner': owner,
            'store_name': 'دكانة أبو فتحي',
            'brand_color': 'ff0b1220',
          }
        : saved.first;
    pending = await repository.pendingCount(owner);
    notifyListeners();
  }

  Future<void> synchronize() async {
    await repository.synchronize(owner);
    if (_disposed) return;
    if (sync.isSynchronized) {
      await _refreshAfterSync();
    } else {
      await _refreshPendingCount();
    }
  }

  Future<void> acknowledgeSyncConflict(Map<String, dynamic> conflict) async {
    final acknowledged = {...conflict, 'status': 'acknowledged'};
    await repository.commit(
      owner: owner,
      rows: [(entity: 'sync_conflicts', row: acknowledged)],
    );
    await reload();
    await synchronize();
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
      // opening_cash is intentionally excluded: only recorded activity counts.
      return calculateCashBalance(
        transactions: transactions,
        movements: movements,
        expenses: expenses,
        transfers: transfers,
      );
    }

  Money get workingCapital => cashBalance + inventoryValue + receivables;

  Money get todaySales {
    final today = DateTime.now();
    var total = const Money.zero();
    final voidedTransactionIds = transactions
        .where((row) => row['voided'] == true)
        .map((row) => row['id'])
        .toSet();
    for (final item in saleItems) {
      if (voidedTransactionIds.contains(item['transaction_id'])) continue;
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

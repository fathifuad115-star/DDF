import 'dart:async';

import 'package:flutter/foundation.dart';

import 'sync_ports.dart';

final class SyncService extends ChangeNotifier {
  SyncService(this.local, this.remote);

  final SyncLocalStore local;
  final SyncRemoteGateway remote;
  Future<void>? _running;
  String? lastError;
  bool isSyncing = false;
  bool isSynchronized = false;

  Future<void> synchronize(String owner) async {
    if (_running case final running?) return running;
    isSyncing = true;
    isSynchronized = false;
    lastError = null;
    notifyListeners();
    final work = _synchronize(owner);
    _running = work;
    try {
      await work;
    } finally {
      if (identical(_running, work)) _running = null;
      isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> _synchronize(String owner) async {
    try {
      while (true) {
        while (true) {
          final pending = await local.pending(owner);
          if (pending.isEmpty) break;
          final first = pending.first;
          await remote.execute(first.operation, first.payload);
          await local.removePending(owner, first.sequence);
        }

        final snapshot = <String, List<Map<String, dynamic>>>{};
        for (final table in [
          'customers',
          'transactions',
          'products',
          'inventory_movements',
          'sale_items',
          'expenses',
          'transfers',
          'store_settings',
        ]) {
          final values = await remote.pull(table, owner);
          snapshot[table] = values
              .map((row) => {
                    ...row,
                    if (table == 'store_settings') 'id': owner,
                  })
              .toList(growable: false);
        }

        await local.replaceRemoteSnapshot(owner, snapshot);
        if (await local.pendingCount(owner) == 0) {
          isSynchronized = true;
          break;
        }
      }
      lastError = null;
    } catch (error) {
      lastError = error.toString();
      isSynchronized = false;
    }
  }

  Timer startPeriodic(String owner, {Duration interval = const Duration(seconds: 30)}) =>
      Timer.periodic(interval, (_) => unawaited(synchronize(owner)));
}

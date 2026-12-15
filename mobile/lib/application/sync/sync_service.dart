import 'dart:async';
import 'dart:convert';

import '../../infrastructure/local/local_database.dart';
import '../../infrastructure/remote/supabase_gateway.dart';

final class SyncService {
  SyncService(this.local, this.remote);

  final LocalDatabase local;
  final SupabaseGateway remote;
  Future<void>? _running;
  String? lastError;

  Future<void> synchronize(String owner) async {
    if (_running case final running?) return running;
    final work = _synchronize(owner);
    _running = work;
    try {
      await work;
    } finally {
      if (identical(_running, work)) _running = null;
    }
  }

  Future<void> _synchronize(String owner) async {
    try {
      do {
        while (true) {
          final pending = await local.pending(owner);
          if (pending.isEmpty) break;
          final first = pending.first;
          final payload = jsonDecode(first['payload']! as String)
              as Map<String, dynamic>;
          await remote.execute(first['operation']! as String, payload);
          await local.removePending(first['sequence']! as int);
        }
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
          await local.replaceEntity(
            owner,
            table,
            values.map((row) => {
              ...row,
              if (table == 'store_settings') 'id': owner,
            }).toList(growable: false),
          );
        }
      } while (await local.pendingCount(owner) > 0);
      lastError = null;
    } catch (error) {
      lastError = error.toString();
    }
  }

  Timer startPeriodic(String owner, {Duration interval = const Duration(seconds: 30)}) =>
      Timer.periodic(interval, (_) => unawaited(synchronize(owner)));
}

import 'dart:async';
import 'dart:io';

import '../../application/sync/sync_service.dart';
import '../../domain/repositories/ledger_repository.dart';
import '../local/local_database.dart';
import '../remote/supabase_gateway.dart';

final class OfflineFirstLedgerRepository implements LedgerRepository {
  OfflineFirstLedgerRepository(this.local, this.remote, this.sync);

  final LocalDatabase local;
  final SupabaseGateway remote;
  final SyncService sync;

  @override
  Future<List<Map<String, dynamic>>> list(String owner, String entity) =>
      local.records(owner, entity);

  @override
  Future<Map<String, dynamic>?> get(String owner, String entity, String id) =>
      local.record(owner, entity, id);

  @override
  Future<void> commit({
    required String owner,
    required List<({String entity, Map<String, dynamic> row})> rows,
    ({String operation, Map<String, dynamic> payload})? operation,
  }) async {
    await local.commit(owner: owner, rows: rows, operation: operation);
    unawaited(sync.synchronize(owner));
  }

  @override
  Future<int> pendingCount(String owner) => local.pendingCount(owner);

  @override
  Future<void> synchronize(String owner) => sync.synchronize(owner);

  @override
  Future<String> uploadImage({
    required String owner,
    required String id,
    required String filePath,
  }) => remote.uploadImage(owner: owner, id: id, file: File(filePath));
}

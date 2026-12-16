import 'package:daftari_mobile/application/sync/sync_ports.dart';
import 'package:daftari_mobile/application/sync/sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a retried sale operation is not applied twice after a lost response', () async {
    final local = _MemorySyncStore([
      const SyncOutboxOperation(
        sequence: 1,
        operation: 'create_customer_sale',
        payload: {'p_transaction_id': 'tx-1'},
      ),
    ]);
    final remote = _MemorySyncRemote()..loseFirstSaleResponse = true;
    final sync = SyncService(local, remote);
    addTearDown(sync.dispose);

    await sync.synchronize('owner-1');
    expect(local.operations, hasLength(1));
    expect(remote.appliedSaleIds, {'tx-1'});
    expect(sync.isSynchronized, isFalse);

    await sync.synchronize('owner-1');
    expect(local.operations, isEmpty);
    expect(remote.saleAttempts, 2);
    expect(remote.appliedSaleIds, {'tx-1'});
    expect(sync.isSynchronized, isTrue);
    expect(sync.lastError, isNull);
  });

  test('a failed pull leaves the local snapshot untouched and reports unsynchronized', () async {
    final local = _MemorySyncStore([
      const SyncOutboxOperation(
        sequence: 1,
        operation: 'upsert_product',
        payload: {'id': 'p-1'},
      ),
    ]);
    final remote = _MemorySyncRemote()..failPullFor = 'transactions';
    final sync = SyncService(local, remote);
    addTearDown(sync.dispose);

    await sync.synchronize('owner-1');
    expect(local.operations, isEmpty);
    expect(local.snapshotApplications, 0);
    expect(sync.isSynchronized, isFalse);
    expect(sync.lastError, isNotNull);

    remote.failPullFor = null;
    await sync.synchronize('owner-1');
    expect(remote.operationAttempts, 1);
    expect(local.snapshotApplications, 1);
    expect(sync.isSynchronized, isTrue);
    expect(sync.lastError, isNull);
  });
}

final class _MemorySyncStore implements SyncLocalStore {
  _MemorySyncStore(this.operations);

  final List<SyncOutboxOperation> operations;
  int snapshotApplications = 0;
  Map<String, List<Map<String, dynamic>>>? snapshot;

  @override
  Future<List<SyncOutboxOperation>> pending(String owner) async =>
      List.unmodifiable(operations);

  @override
  Future<int> pendingCount(String owner) async => operations.length;

  @override
  Future<void> removePending(String owner, int sequence) async {
    operations.removeWhere((item) => item.sequence == sequence);
  }

  @override
  Future<void> replaceRemoteSnapshot(
    String owner,
    Map<String, List<Map<String, dynamic>>> entities,
  ) async {
    snapshotApplications++;
    snapshot = entities;
  }
}

final class _MemorySyncRemote implements SyncRemoteGateway {
  final Set<String> appliedSaleIds = {};
  int operationAttempts = 0;
  int saleAttempts = 0;
  bool loseFirstSaleResponse = false;
  String? failPullFor;

  @override
  Future<void> execute(String operation, Map<String, dynamic> payload) async {
    operationAttempts++;
    if (operation == 'create_customer_sale') {
      saleAttempts++;
      appliedSaleIds.add(payload['p_transaction_id'] as String);
      if (loseFirstSaleResponse) {
        loseFirstSaleResponse = false;
        throw StateError('simulated response loss');
      }
    }
  }

  @override
  Future<List<Map<String, dynamic>>> pull(String table, String owner) async {
    if (table == failPullFor) throw StateError('simulated pull failure');
    return [];
  }
}

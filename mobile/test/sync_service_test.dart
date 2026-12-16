import 'package:daftari_mobile/application/sync/sync_ports.dart';
import 'package:daftari_mobile/application/sync/sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only known stock RPC business-rule failures are permanent', () {
    expect(
      classifyBusinessRejection(
        operation: 'create_customer_sale',
        code: 'P0001',
        message: 'Insufficient stock for tea',
      ),
      isA<PermanentSyncRejection>(),
    );
    expect(
      classifyBusinessRejection(
        operation: 'create_customer_sale',
        code: 'P0001',
        message: 'Authentication required',
      ),
      isNull,
    );
    expect(
      classifyBusinessRejection(
        operation: 'create_customer_sale',
        code: '08006',
        message: 'connection failure',
      ),
      isNull,
    );
    expect(
      classifyBusinessRejection(
        operation: 'upsert_product',
        code: 'P0001',
        message: 'Insufficient stock for tea',
      ),
      isNull,
    );
  });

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

  test('temporary operation failures stay queued and retry successfully', () async {
    final local = _MemorySyncStore([
      const SyncOutboxOperation(
        sequence: 1,
        operation: 'upsert_product',
        payload: {'id': 'p-1'},
      ),
    ]);
    final remote = _MemorySyncRemote()..failNextOperation = true;
    final sync = SyncService(local, remote);
    addTearDown(sync.dispose);

    await sync.synchronize('owner-1');
    expect(local.operations, hasLength(1));
    expect(sync.isSynchronized, isFalse);

    await sync.synchronize('owner-1');
    expect(local.operations, isEmpty);
    expect(remote.operationAttempts, 2);
    expect(sync.isSynchronized, isTrue);
  });

  test('permanent sale rejection rolls back optimistic rows and records a conflict', () async {
    final local = _MemorySyncStore([
      const SyncOutboxOperation(
        sequence: 1,
        operation: 'create_customer_sale',
        payload: {'p_transaction_id': 'tx-rejected'},
      ),
    ])
      ..records = {
        'transactions': [
          {'id': 'tx-rejected', 'amount': 18},
        ],
        'products': [
          {'id': 'p-1', 'qty_on_hand': 0},
        ],
      };
    final remote = _MemorySyncRemote()
      ..permanentlyRejectSale = true
      ..snapshot = {
        'transactions': [],
        'products': [
          {'id': 'p-1', 'qty_on_hand': 4},
        ],
      };
    final sync = SyncService(local, remote);
    addTearDown(sync.dispose);

    await sync.synchronize('owner-1');

    expect(local.operations, isEmpty);
    expect(local.records['transactions'], isEmpty);
    expect(local.records['products'], [
      {'id': 'p-1', 'qty_on_hand': 4},
    ]);
    expect(local.conflicts, hasLength(1));
    expect(local.conflicts.single['status'], 'unresolved');
    expect(
      (local.conflicts.single['operation_payload'] as Map)['p_transaction_id'],
      'tx-rejected',
    );
    expect(sync.hasReconciledRejection, isTrue);
    expect(sync.isSynchronized, isFalse);
    expect(sync.lastError, 'rejected_operations');
  });

  test('a rejected sale does not block a later independent operation', () async {
    final local = _MemorySyncStore([
      const SyncOutboxOperation(
        sequence: 1,
        operation: 'create_customer_sale',
        payload: {'p_transaction_id': 'tx-rejected'},
      ),
      const SyncOutboxOperation(
        sequence: 2,
        operation: 'upsert_product',
        payload: {'id': 'p-independent'},
      ),
    ]);
    final remote = _MemorySyncRemote()..permanentlyRejectSale = true;
    final sync = SyncService(local, remote);
    addTearDown(sync.dispose);

    await sync.synchronize('owner-1');

    expect(local.operations, isEmpty);
    expect(remote.appliedOperations, ['upsert_product']);
    expect(local.conflicts, hasLength(1));
    expect(sync.isSynchronized, isFalse);
  });

  test('a rejected sale remains retryable until reconciliation is safely stored', () async {
    final local = _MemorySyncStore([
      const SyncOutboxOperation(
        sequence: 1,
        operation: 'create_customer_sale',
        payload: {'p_transaction_id': 'tx-rejected'},
      ),
    ]);
    final remote = _MemorySyncRemote()
      ..permanentlyRejectSale = true
      ..failPullFor = 'customers';
    final sync = SyncService(local, remote);
    addTearDown(sync.dispose);

    await sync.synchronize('owner-1');
    expect(local.operations, hasLength(1));
    expect(local.conflicts, isEmpty);
    expect(sync.isSynchronized, isFalse);

    remote
      ..permanentlyRejectSale = true
      ..failPullFor = null;
    await sync.synchronize('owner-1');
    expect(local.operations, isEmpty);
    expect(local.conflicts, hasLength(1));
    expect(sync.isSynchronized, isFalse);
  });
}

final class _MemorySyncStore implements SyncLocalStore {
  _MemorySyncStore(this.operations);

  final List<SyncOutboxOperation> operations;
  int snapshotApplications = 0;
  Map<String, List<Map<String, dynamic>>>? snapshot;
  Map<String, List<Map<String, dynamic>>> records = {};
  final List<Map<String, dynamic>> conflicts = [];

  @override
  Future<List<SyncOutboxOperation>> pending(String owner) async =>
      List.unmodifiable(operations);

  @override
  Future<int> pendingCount(String owner) async => operations.length;

  @override
  Future<int> unresolvedConflictCount(String owner) async =>
      conflicts.where((row) => row['status'] == 'unresolved').length;

  @override
  Future<List<Map<String, dynamic>>> syncConflicts(String owner) async =>
      List.unmodifiable(conflicts);

  @override
  Future<void> removePending(String owner, int sequence) async {
    operations.removeWhere((item) => item.sequence == sequence);
  }

  @override
  Future<void> rejectPending({
    required String owner,
    required int sequence,
    required String operation,
    required Map<String, dynamic> operationPayload,
    required String userMessage,
    required Map<String, List<Map<String, dynamic>>> authoritativeSnapshot,
  }) async {
    operations.removeWhere((item) => item.sequence == sequence);
    await replaceRemoteSnapshot(owner, authoritativeSnapshot);
    conflicts.add({
      'operation': operation,
      'operation_payload': operationPayload,
      'message': userMessage,
      'status': 'unresolved',
    });
  }

  @override
  Future<void> replaceRemoteSnapshot(
    String owner,
    Map<String, List<Map<String, dynamic>>> entities,
  ) async {
    snapshotApplications++;
    snapshot = entities;
    records = {for (final entry in entities.entries) entry.key: entry.value};
  }
}

final class _MemorySyncRemote implements SyncRemoteGateway {
  final Set<String> appliedSaleIds = {};
  final List<String> appliedOperations = [];
  int operationAttempts = 0;
  int saleAttempts = 0;
  bool loseFirstSaleResponse = false;
  bool permanentlyRejectSale = false;
  bool failNextOperation = false;
  String? failPullFor;
  Map<String, List<Map<String, dynamic>>> snapshot = {};

  @override
  Future<void> execute(String operation, Map<String, dynamic> payload) async {
    operationAttempts++;
    if (failNextOperation) {
      failNextOperation = false;
      throw StateError('simulated temporary failure');
    }
    if (operation == 'create_customer_sale') {
      saleAttempts++;
      if (permanentlyRejectSale) {
        permanentlyRejectSale = false;
        throw const PermanentSyncRejection('stock conflict');
      }
      appliedSaleIds.add(payload['p_transaction_id'] as String);
      if (loseFirstSaleResponse) {
        loseFirstSaleResponse = false;
        throw StateError('simulated response loss');
      }
    }
    appliedOperations.add(operation);
  }

  @override
  Future<List<Map<String, dynamic>>> pull(String table, String owner) async {
    if (table == failPullFor) throw StateError('simulated pull failure');
    return snapshot[table] ?? [];
  }
}

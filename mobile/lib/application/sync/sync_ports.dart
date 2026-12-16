typedef LocalSyncRow = ({String entity, Map<String, dynamic> row});

final class SyncOutboxOperation {
  const SyncOutboxOperation({
    required this.sequence,
    required this.operation,
    required this.payload,
  });

  final int sequence;
  final String operation;
  final Map<String, dynamic> payload;
}

abstract interface class SyncLocalStore {
  Future<List<SyncOutboxOperation>> pending(String owner);
  Future<void> removePending(String owner, int sequence);
  Future<int> pendingCount(String owner);
  Future<void> replaceRemoteSnapshot(
    String owner,
    Map<String, List<Map<String, dynamic>>> entities,
  );
}

abstract interface class SyncRemoteGateway {
  Future<void> execute(String operation, Map<String, dynamic> payload);
  Future<List<Map<String, dynamic>>> pull(String table, String owner);
}

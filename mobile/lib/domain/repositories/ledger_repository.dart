abstract interface class LedgerRepository {
  Future<List<Map<String, dynamic>>> list(String owner, String entity);
  Future<Map<String, dynamic>?> get(
    String owner,
    String entity,
    String id,
  );
  Future<void> commit({
    required String owner,
    required List<({String entity, Map<String, dynamic> row})> rows,
    ({String operation, Map<String, dynamic> payload})? operation,
  });
  Future<int> pendingCount(String owner);
  Future<void> synchronize(String owner);
  Future<String> uploadImage({
    required String owner,
    required String id,
    required String filePath,
  });
}

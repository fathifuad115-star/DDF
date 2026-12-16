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

/// A server-side business rule rejected an operation permanently.
/// This is distinct from connectivity, authentication, and server failures.
final class PermanentSyncRejection implements Exception {
  const PermanentSyncRejection(this.userMessage);

  final String userMessage;
}

PermanentSyncRejection? classifyBusinessRejection({
  required String operation,
  required String? code,
  required String message,
}) {
  // SQL RAISE EXCEPTION uses P0001. Only known business-rule failures from
  // stock RPCs are permanent; authentication, RLS and unknown errors retry.
  if (code != 'P0001' ||
      message.toLowerCase().contains('authentication required')) {
    return null;
  }
  final lowerMessage = message.toLowerCase();
  if (!{
    'record_stock_purchase',
    'create_customer_sale',
    'create_customer_debt',
  }.contains(operation)) {
    return null;
  }
  if (lowerMessage.contains('insufficient stock')) {
    return const PermanentSyncRejection(
      'رُفضت العملية لأن المخزون المتاح تغيّر. راجع الكمية ثم أعد تسجيلها.',
    );
  }
  if (lowerMessage.contains('customer not found')) {
    return const PermanentSyncRejection(
      'رُفضت العملية لأن الزبون لم يعد متاحًا. راجع سجل الزبون.',
    );
  }
  if (lowerMessage.contains('product not found')) {
    return const PermanentSyncRejection(
      'رُفضت العملية لأن أحد الأصناف لم يعد متاحًا. راجع الأصناف والكميات.',
    );
  }
  if (lowerMessage.contains('invalid purchase values') ||
      lowerMessage.contains('invalid item quantity') ||
      lowerMessage.contains('needs at least one item') ||
      lowerMessage.contains('sale total must be positive') ||
      lowerMessage.contains('debt amount must be positive') ||
      lowerMessage.contains('additional amount cannot be negative') ||
      lowerMessage.contains('items must be an array')) {
    return const PermanentSyncRejection(
      'رُفضت العملية بسبب بيانات غير صالحة. راجعها ثم أعد تسجيلها.',
    );
  }
  return null;
}

abstract interface class SyncLocalStore {
  Future<List<SyncOutboxOperation>> pending(String owner);
  Future<void> removePending(String owner, int sequence);
  Future<void> rejectPending({
    required String owner,
    required int sequence,
    required String operation,
    required Map<String, dynamic> operationPayload,
    required String userMessage,
    required Map<String, List<Map<String, dynamic>>> authoritativeSnapshot,
  });
  Future<int> pendingCount(String owner);
  Future<int> unresolvedConflictCount(String owner);
  Future<List<Map<String, dynamic>>> syncConflicts(String owner);
  Future<void> replaceRemoteSnapshot(
    String owner,
    Map<String, List<Map<String, dynamic>>> entities,
  );
}

abstract interface class SyncRemoteGateway {
  Future<void> execute(String operation, Map<String, dynamic> payload);
  Future<List<Map<String, dynamic>>> pull(String table, String owner);
}

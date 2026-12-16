import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../application/sync/sync_ports.dart';

final class SupabaseGateway implements SyncRemoteGateway {
  SupabaseGateway(this.client);

  final SupabaseClient client;

  @override
  Future<void> execute(String operation, Map<String, dynamic> payload) async {
    try {
      switch (operation) {
        case 'upsert_customer':
          await client.from('customers').upsert(payload);
          return;
        case 'upsert_transaction':
          await client.from('transactions').upsert(payload);
          return;
        case 'upsert_product':
          await client.from('products').upsert(payload);
          return;
        case 'upsert_expense':
          await client.from('expenses').upsert(payload);
          return;
        case 'upsert_transfer':
          await client.from('transfers').upsert(payload);
          return;
        case 'upsert_settings':
          final row = Map<String, dynamic>.from(payload)..remove('id');
          await client.from('store_settings').upsert(row);
          return;
        case 'record_stock_purchase':
          await client.rpc('record_stock_purchase', params: payload);
          return;
        case 'create_customer_sale':
          await client.rpc('create_customer_sale', params: payload);
          return;
        case 'create_customer_debt':
          await client.rpc('create_customer_debt', params: payload);
          return;
        default:
          throw StateError('Unsupported queued operation: $operation');
      }
    } on PostgrestException catch (error) {
      final rejection = classifyBusinessRejection(
        operation: operation,
        code: error.code,
        message: error.message,
      );
      if (rejection != null) throw rejection;
      rethrow;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> pull(String table, String owner) async {
    final result = <Map<String, dynamic>>[];
    for (var offset = 0; ; offset += 1000) {
      final page = await client
          .from(table)
          .select()
          .eq('owner', owner)
          .order(table == 'store_settings' ? 'owner' : 'id')
          .range(offset, offset + 999);
      result.addAll(List<Map<String, dynamic>>.from(page));
      if (page.length < 1000) return result;
    }
  }

  Future<String> uploadImage({
    required String owner,
    required String id,
    required File file,
  }) async {
    final extension = file.path.split('.').last.toLowerCase();
    final contentType = switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    final storagePath = '$owner/$id.$extension';
    await client.storage.from('shop-assets').upload(
          storagePath,
          file,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );
    return client.storage.from('shop-assets').getPublicUrl(storagePath);
  }
}

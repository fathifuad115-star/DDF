import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'application/sync/sync_service.dart';
import 'infrastructure/local/local_database.dart';
import 'infrastructure/remote/supabase_gateway.dart';
import 'infrastructure/repositories/offline_first_ledger_repository.dart';
import 'presentation/app.dart';

const supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://aistdyazcpadkpaplmhe.supabase.co',
);
const supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: 'sb_publishable_MttDTXE4ItWFJHQWhR_7fg_3yWBtMYp',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );
  final local = LocalDatabase();
  final gateway = SupabaseGateway(Supabase.instance.client);
  final sync = SyncService(local, gateway);
  final repository = OfflineFirstLedgerRepository(local, gateway, sync);
  runApp(DaftariApp(repository: repository, sync: sync));
}

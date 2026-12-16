import 'dart:convert';
import 'dart:io' show Platform;

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../application/sync/sync_ports.dart';

final class LocalDatabase implements SyncLocalStore {
  LocalDatabase({this.databasePath});

  static const _outboxVersionKey = '_daftari_outbox_version';
  final String? databasePath;
  Database? _database;

  Future<Database> get database async {
    if (_database case final database?) return database;
    final file = databasePath ?? (Platform.isWindows
        ? path.join(
            (await getApplicationSupportDirectory()).path,
            'databases',
            'daftari_mobile.db',
          )
        : path.join(await getDatabasesPath(), 'daftari_mobile.db'));
    final opened = await openDatabase(
      file,
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE records (
            owner TEXT NOT NULL,
            entity TEXT NOT NULL,
            id TEXT NOT NULL,
            payload TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            PRIMARY KEY(owner, entity, id)
          )
        ''');
        await db.execute('''
          CREATE TABLE outbox (
            sequence INTEGER PRIMARY KEY AUTOINCREMENT,
            owner TEXT NOT NULL,
            operation TEXT NOT NULL,
            payload TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX outbox_owner_sequence ON outbox(owner, sequence)',
        );
      },
    );
    _database = opened;
    return opened;
  }

  Future<List<Map<String, dynamic>>> records(String owner, String entity) async {
    final rows = await (await database).query(
      'records',
      where: 'owner = ? AND entity = ?',
      whereArgs: [owner, entity],
      orderBy: 'updated_at DESC',
    );
    return rows
        .map((row) => jsonDecode(row['payload']! as String) as Map<String, dynamic>)
        .toList(growable: false);
  }

  Future<Map<String, dynamic>?> record(
    String owner,
    String entity,
    String id,
  ) async {
    final rows = await (await database).query(
      'records',
      where: 'owner = ? AND entity = ? AND id = ?',
      whereArgs: [owner, entity, id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return jsonDecode(rows.first['payload']! as String) as Map<String, dynamic>;
  }

  Future<void> commit({
    required String owner,
    required List<({String entity, Map<String, dynamic> row})> rows,
    ({String operation, Map<String, dynamic> payload})? operation,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final now = DateTime.now().toUtc().toIso8601String();
      for (final item in rows) {
        final row = {...item.row, 'owner': owner};
        await txn.insert(
          'records',
          {
            'owner': owner,
            'entity': item.entity,
            'id': row['id'] as String,
            'payload': jsonEncode(row),
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      if (operation case final op?) {
        final localRows = [
          for (final item in rows)
            {
              'entity': item.entity,
              'row': {...item.row, 'owner': owner},
            },
        ];
        await txn.insert('outbox', {
          'owner': owner,
          'operation': op.operation,
          'payload': jsonEncode({
            _outboxVersionKey: 1,
            'operation_payload': op.payload,
            'local_rows': localRows,
          }),
          'created_at': now,
        });
      }
    });
  }

  @override
  Future<List<SyncOutboxOperation>> pending(String owner) async {
    final rows = await (await database).query(
      'outbox',
      where: 'owner = ?',
      whereArgs: [owner],
      orderBy: 'sequence ASC',
    );
    return rows.map((row) {
      final stored = Map<String, dynamic>.from(
        jsonDecode(row['payload']! as String) as Map,
      );
      final isEnvelope = stored[_outboxVersionKey] == 1 &&
          stored['operation_payload'] is Map;
      return SyncOutboxOperation(
        sequence: row['sequence']! as int,
        operation: row['operation']! as String,
        payload: isEnvelope
            ? Map<String, dynamic>.from(stored['operation_payload'] as Map)
            : stored,
      );
    }).toList(growable: false);
  }

  @override
  Future<void> removePending(String owner, int sequence) async {
    await (await database).delete(
      'outbox',
      where: 'owner = ? AND sequence = ?',
      whereArgs: [owner, sequence],
    );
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
    final db = await database;
    await db.transaction((txn) async {
      final conflictId = sequence.toString();
      final existingConflict = await txn.query(
        'records',
        columns: ['id'],
        where: 'owner = ? AND entity = ? AND id = ?',
        whereArgs: [owner, 'sync_conflicts', conflictId],
        limit: 1,
      );
      if (existingConflict.isNotEmpty) return;

      final pendingRows = await txn.query(
        'outbox',
        columns: ['sequence', 'payload'],
        where: 'owner = ?',
        whereArgs: [owner],
        orderBy: 'sequence ASC',
      );
      final optimisticRows = <LocalSyncRow>[];
      for (final pending in pendingRows) {
        if (pending['sequence'] == sequence) continue;
        optimisticRows.addAll(_optimisticRowsFrom(pending['payload']! as String));
      }

      final now = DateTime.now().toUtc().toIso8601String();
      await _applySnapshot(txn, owner, authoritativeSnapshot, now);
      await txn.delete(
        'outbox',
        where: 'owner = ? AND sequence = ?',
        whereArgs: [owner, sequence],
      );
      await _restoreOptimisticRows(txn, owner, optimisticRows, now);

      final row = {
        'id': conflictId,
        'owner': owner,
        'operation': operation,
        'operation_payload': operationPayload,
        'message': userMessage,
        'status': 'unresolved',
        'created_at': now,
      };
      await txn.insert(
        'records',
        {
          'owner': owner,
          'entity': 'sync_conflicts',
          'id': conflictId,
          'payload': jsonEncode(row),
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  @override
  Future<int> unresolvedConflictCount(String owner) async {
    final conflicts = await records(owner, 'sync_conflicts');
    return conflicts.where((row) => row['status'] == 'unresolved').length;
  }

  @override
  Future<List<Map<String, dynamic>>> syncConflicts(String owner) async =>
      records(owner, 'sync_conflicts');

  @override
  Future<void> replaceRemoteSnapshot(
    String owner,
    Map<String, List<Map<String, dynamic>>> entities,
  ) async {
    final db = await database;
    await db.transaction((txn) async {
      final now = DateTime.now().toUtc().toIso8601String();
      final pendingRows = await txn.query(
        'outbox',
        columns: ['payload'],
        where: 'owner = ?',
        whereArgs: [owner],
        orderBy: 'sequence ASC',
      );
      final optimisticRows = <LocalSyncRow>[];
      for (final pending in pendingRows) {
        optimisticRows.addAll(_optimisticRowsFrom(pending['payload']! as String));
      }

      await _applySnapshot(txn, owner, entities, now);
      await _restoreOptimisticRows(txn, owner, optimisticRows, now);
    });
  }

  List<LocalSyncRow> _optimisticRowsFrom(String encodedPayload) {
    final stored = Map<String, dynamic>.from(jsonDecode(encodedPayload) as Map);
    if (stored[_outboxVersionKey] != 1 || stored['local_rows'] is! List) {
      return const [];
    }
    return [
      for (final value in stored['local_rows'] as List<dynamic>)
        (
          entity: Map<String, dynamic>.from(value as Map)['entity']! as String,
          row: Map<String, dynamic>.from(
            Map<String, dynamic>.from(value as Map)['row']! as Map,
          ),
        ),
    ];
  }

  Future<void> _applySnapshot(
    Transaction txn,
    String owner,
    Map<String, List<Map<String, dynamic>>> entities,
    String now,
  ) async {
    for (final entry in entities.entries) {
      await txn.delete(
        'records',
        where: 'owner = ? AND entity = ?',
        whereArgs: [owner, entry.key],
      );
      final batch = txn.batch();
      for (final value in entry.value) {
        final row = {...value, 'owner': owner};
        batch.insert('records', {
          'owner': owner,
          'entity': entry.key,
          'id': row['id'] as String,
          'payload': jsonEncode(row),
          'updated_at': now,
        });
      }
      await batch.commit(noResult: true);
    }
  }

  Future<void> _restoreOptimisticRows(
    Transaction txn,
    String owner,
    List<LocalSyncRow> optimisticRows,
    String now,
  ) async {
    if (optimisticRows.isEmpty) return;
    final batch = txn.batch();
    for (final item in optimisticRows) {
      final row = {...item.row, 'owner': owner};
      batch.insert(
        'records',
        {
          'owner': owner,
          'entity': item.entity,
          'id': row['id'] as String,
          'payload': jsonEncode(row),
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<int> pendingCount(String owner) async =>
      Sqflite.firstIntValue(await (await database).rawQuery(
        'SELECT COUNT(*) FROM outbox WHERE owner = ?',
        [owner],
      )) ??
      0;
}

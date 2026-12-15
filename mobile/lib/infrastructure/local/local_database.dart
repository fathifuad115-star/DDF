import 'dart:convert';
import 'dart:io' show Platform;

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

final class LocalDatabase {
  Database? _database;

  Future<Database> get database async {
    if (_database case final database?) return database;
    final file = Platform.isWindows
        ? path.join(
            (await getApplicationSupportDirectory()).path,
            'databases',
            'daftari_mobile.db',
          )
        : path.join(await getDatabasesPath(), 'daftari_mobile.db');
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
        await txn.insert('outbox', {
          'owner': owner,
          'operation': op.operation,
          'payload': jsonEncode(op.payload),
          'created_at': now,
        });
      }
    });
  }

  Future<List<Map<String, dynamic>>> pending(String owner) async {
    return (await (await database).query(
      'outbox',
      where: 'owner = ?',
      whereArgs: [owner],
      orderBy: 'sequence ASC',
    )).toList(growable: false);
  }

  Future<void> removePending(int sequence) async {
    await (await database).delete(
      'outbox',
      where: 'sequence = ?',
      whereArgs: [sequence],
    );
  }

  Future<void> replaceEntity(
    String owner,
    String entity,
    List<Map<String, dynamic>> values,
  ) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'records',
        where: 'owner = ? AND entity = ?',
        whereArgs: [owner, entity],
      );
      final batch = txn.batch();
      final now = DateTime.now().toUtc().toIso8601String();
      for (final value in values) {
        final row = {...value, 'owner': owner};
        batch.insert('records', {
          'owner': owner,
          'entity': entity,
          'id': row['id'] as String,
          'payload': jsonEncode(row),
          'updated_at': now,
        });
      }
      await batch.commit(noResult: true);
    });
  }

  Future<int> pendingCount(String owner) async =>
      Sqflite.firstIntValue(await (await database).rawQuery(
        'SELECT COUNT(*) FROM outbox WHERE owner = ?',
        [owner],
      )) ??
      0;
}

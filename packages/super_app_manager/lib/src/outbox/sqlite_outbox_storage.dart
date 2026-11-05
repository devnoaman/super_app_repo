import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:super_app_common/super_app_common.dart';

import 'outbox_storage.dart';

/// Default [OutboxStorage]: one SQLite table in the app's databases folder.
class SqliteOutboxStorage implements OutboxStorage {
  /// [factory] and [path] are for tests.
  SqliteOutboxStorage({DatabaseFactory? factory, String? path})
    : _factory = factory,
      _path = path;

  final DatabaseFactory? _factory;
  final String? _path;
  Future<Database>? _db;

  static const _table = 'outbox';

  Future<Database> get _database => _db ??= _open();

  Future<Database> _open() async {
    final factory = _factory ?? databaseFactory;
    final path =
        _path ??
        p.join(await factory.getDatabasesPath(), 'super_app_outbox.db');
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE $_table (
              user_id TEXT NOT NULL,
              mini_app_id TEXT NOT NULL,
              id TEXT NOT NULL,
              service TEXT,
              status TEXT NOT NULL,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              item TEXT NOT NULL,
              headers TEXT NOT NULL,
              body TEXT,
              max_attempts INTEGER NOT NULL,
              PRIMARY KEY (user_id, mini_app_id, id)
            )''');
          await db.execute(
            'CREATE INDEX outbox_by_status ON $_table (status, created_at)',
          );
        },
      ),
    );
  }

  @override
  Future<void> put(OutboxEntry entry) async {
    final db = await _database;
    await db.insert(_table, {
      'user_id': entry.userId,
      'mini_app_id': entry.miniAppId,
      'id': entry.item.id,
      'service': entry.item.service,
      'status': entry.item.status.name,
      'created_at': entry.item.createdAt.millisecondsSinceEpoch,
      'updated_at': entry.item.updatedAt.millisecondsSinceEpoch,
      'item': jsonEncode(entry.item.toJson()),
      'headers': jsonEncode(entry.headers),
      'body': entry.body,
      'max_attempts': entry.maxAttempts,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<OutboxEntry?> get(String userId, String miniAppId, String id) async {
    final db = await _database;
    final rows = await db.query(
      _table,
      where: 'user_id = ? AND mini_app_id = ? AND id = ?',
      whereArgs: [userId, miniAppId, id],
      limit: 1,
    );
    return rows.isEmpty ? null : _entry(rows.first);
  }

  @override
  Future<List<OutboxEntry>> list({
    String? userId,
    String? miniAppId,
    String? service,
    OutboxStatus? status,
  }) async {
    final db = await _database;
    final filters = {
      'user_id': ?userId,
      'mini_app_id': ?miniAppId,
      'service': ?service,
      'status': ?status?.name,
    };
    final rows = await db.query(
      _table,
      where: filters.isEmpty
          ? null
          : filters.keys.map((column) => '$column = ?').join(' AND '),
      whereArgs: filters.values.toList(),
      orderBy: 'created_at ASC',
    );
    return rows.map(_entry).toList();
  }

  @override
  Future<int> countPending(String userId, String miniAppId) async {
    final db = await _database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM $_table '
      'WHERE user_id = ? AND mini_app_id = ? AND status = ?',
      [userId, miniAppId, OutboxStatus.pending.name],
    );
    return rows.first['n'] as int;
  }

  @override
  Future<bool> delete(String userId, String miniAppId, String id) async {
    final db = await _database;
    final n = await db.delete(
      _table,
      where: 'user_id = ? AND mini_app_id = ? AND id = ?',
      whereArgs: [userId, miniAppId, id],
    );
    return n > 0;
  }

  @override
  Future<int> clear({
    String? userId,
    String? miniAppId,
    OutboxStatus? status,
    DateTime? updatedBefore,
  }) async {
    final db = await _database;
    final clauses = <String>[];
    final args = <Object>[];
    void add(String clause, Object? value) {
      if (value == null) return;
      clauses.add(clause);
      args.add(value);
    }

    add('user_id = ?', userId);
    add('mini_app_id = ?', miniAppId);
    add('status = ?', status?.name);
    add('updated_at < ?', updatedBefore?.millisecondsSinceEpoch);
    return db.delete(
      _table,
      where: clauses.isEmpty ? null : clauses.join(' AND '),
      whereArgs: args,
    );
  }

  static OutboxEntry _entry(Map<String, Object?> row) => OutboxEntry(
    userId: row['user_id'] as String,
    miniAppId: row['mini_app_id'] as String,
    item: OutboxItem.fromJson(jsonDecode(row['item'] as String)),
    headers: Map<String, String>.from(
      jsonDecode(row['headers'] as String) as Map,
    ),
    body: row['body'] as String?,
    maxAttempts: row['max_attempts'] as int,
  );
}

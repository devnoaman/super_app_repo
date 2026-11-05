import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:super_app_common/super_app_common.dart';

import 'draft_storage.dart';

/// Default [DraftStorage]: one SQLite table in the app's databases folder.
class SqliteDraftStorage implements DraftStorage {
  /// [factory] and [path] are for tests (e.g. `databaseFactoryFfi` with
  /// `inMemoryDatabasePath`).
  SqliteDraftStorage({DatabaseFactory? factory, String? path})
    : _factory = factory,
      _path = path;

  final DatabaseFactory? _factory;
  final String? _path;
  Future<Database>? _db;

  static const _table = 'drafts';

  Future<Database> get _database => _db ??= _open();

  Future<Database> _open() async {
    final factory = _factory ?? databaseFactory;
    final path =
        _path ??
        p.join(await factory.getDatabasesPath(), 'super_app_drafts.db');
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE $_table (
              user_id TEXT NOT NULL,
              mini_app_id TEXT NOT NULL,
              service TEXT NOT NULL,
              id TEXT NOT NULL,
              title TEXT,
              data TEXT NOT NULL,
              schema_version INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              expires_at INTEGER,
              PRIMARY KEY (user_id, mini_app_id, service, id)
            )''');
          await db.execute(
            'CREATE INDEX drafts_by_updated ON $_table '
            '(user_id, mini_app_id, updated_at DESC)',
          );
        },
      ),
    );
    await db.delete(
      _table,
      where: 'expires_at IS NOT NULL AND expires_at <= ?',
      whereArgs: [_now],
    );
    return db;
  }

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  static const _live = '(expires_at IS NULL OR expires_at > ?)';

  @override
  Future<void> put(DraftScope scope, Draft draft) async {
    final db = await _database;
    await db.insert(_table, {
      'user_id': scope.userId,
      'mini_app_id': scope.miniAppId,
      'service': draft.service,
      'id': draft.id,
      'title': draft.title,
      'data': jsonEncode(draft.data),
      'schema_version': draft.schemaVersion,
      'updated_at': draft.updatedAt.millisecondsSinceEpoch,
      'expires_at': draft.expiresAt?.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<Draft?> get(DraftScope scope, String service, String id) async {
    final db = await _database;
    final rows = await db.query(
      _table,
      where:
          'user_id = ? AND mini_app_id = ? AND service = ? AND id = ? AND $_live',
      whereArgs: [scope.userId, scope.miniAppId, service, id, _now],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final info = _info(rows.first);
    return Draft(
      service: info.service,
      id: info.id,
      title: info.title,
      schemaVersion: info.schemaVersion,
      updatedAt: info.updatedAt,
      expiresAt: info.expiresAt,
      data: Map<String, Object?>.from(
        jsonDecode(rows.first['data'] as String) as Map,
      ),
    );
  }

  @override
  Future<List<DraftInfo>> list(DraftScope scope, {String? service}) async {
    final db = await _database;
    final rows = await db.query(
      _table,
      columns: [
        'service',
        'id',
        'title',
        'schema_version',
        'updated_at',
        'expires_at',
      ],
      where:
          'user_id = ? AND mini_app_id = ? AND $_live'
          '${service == null ? '' : ' AND service = ?'}',
      whereArgs: [scope.userId, scope.miniAppId, _now, ?service],
      orderBy: 'updated_at DESC',
    );
    return rows.map(_info).toList();
  }

  @override
  Future<int> count(DraftScope scope) async {
    final db = await _database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM $_table '
      'WHERE user_id = ? AND mini_app_id = ? AND $_live',
      [scope.userId, scope.miniAppId, _now],
    );
    return rows.first['n'] as int;
  }

  @override
  Future<bool> delete(DraftScope scope, String service, String id) async {
    final db = await _database;
    final n = await db.delete(
      _table,
      where: 'user_id = ? AND mini_app_id = ? AND service = ? AND id = ?',
      whereArgs: [scope.userId, scope.miniAppId, service, id],
    );
    return n > 0;
  }

  @override
  Future<int> clear({
    String? userId,
    String? miniAppId,
    String? service,
  }) async {
    final db = await _database;
    final filters = {
      'user_id': ?userId,
      'mini_app_id': ?miniAppId,
      'service': ?service,
    };
    return db.delete(
      _table,
      where: filters.isEmpty
          ? null
          : filters.keys.map((column) => '$column = ?').join(' AND '),
      whereArgs: filters.values.toList(),
    );
  }

  static DraftInfo _info(Map<String, Object?> row) => DraftInfo(
    service: row['service'] as String,
    id: row['id'] as String,
    title: row['title'] as String?,
    schemaVersion: row['schema_version'] as int,
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at'] as int),
    expiresAt: row['expires_at'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(row['expires_at'] as int),
  );
}

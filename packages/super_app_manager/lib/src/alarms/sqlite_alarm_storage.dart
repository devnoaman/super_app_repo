import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:super_app_common/super_app_common.dart';

import 'alarm_storage.dart';

class SqliteAlarmStorage implements AlarmStorage {
  SqliteAlarmStorage({DatabaseFactory? factory, String? path})
    : _factory = factory,
      _path = path;

  final DatabaseFactory? _factory;
  final String? _path;
  Future<Database>? _db;

  static const _table = 'alarms';

  Future<Database> get _database => _db ??= _open();

  Future<Database> _open() async {
    final factory = _factory ?? databaseFactory;
    final path =
        _path ??
        p.join(await factory.getDatabasesPath(), 'super_app_alarms.db');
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
              notification_id INTEGER NOT NULL,
              alarm TEXT NOT NULL,
              PRIMARY KEY (user_id, mini_app_id, id)
            )''');
        },
      ),
    );
  }

  AlarmRecord _fromRow(Map<String, Object?> row) => AlarmRecord(
    userId: row['user_id'] as String,
    miniAppId: row['mini_app_id'] as String,
    notificationId: row['notification_id'] as int,
    alarm: ScheduledAlarm.fromJson(jsonDecode(row['alarm'] as String)),
  );

  @override
  Future<void> put(AlarmRecord record) async {
    final db = await _database;
    await db.insert(_table, {
      'user_id': record.userId,
      'mini_app_id': record.miniAppId,
      'id': record.alarm.id,
      'notification_id': record.notificationId,
      'alarm': jsonEncode(record.alarm.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<AlarmRecord?> get(String userId, String miniAppId, String id) async {
    final db = await _database;
    final rows = await db.query(
      _table,
      where: 'user_id = ? AND mini_app_id = ? AND id = ?',
      whereArgs: [userId, miniAppId, id],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<List<AlarmRecord>> list({String? userId, String? miniAppId}) async {
    final db = await _database;
    final clauses = [
      if (userId != null) 'user_id = ?',
      if (miniAppId != null) 'mini_app_id = ?',
    ];
    final rows = await db.query(
      _table,
      where: clauses.isEmpty ? null : clauses.join(' AND '),
      whereArgs: clauses.isEmpty
          ? null
          : [if (userId != null) userId, if (miniAppId != null) miniAppId],
    );
    final items = [for (final row in rows) _fromRow(row)]
      ..sort((a, b) => a.alarm.at.compareTo(b.alarm.at));
    return items;
  }

  @override
  Future<int> count(String userId, String miniAppId) async =>
      (await list(userId: userId, miniAppId: miniAppId)).length;

  @override
  Future<bool> delete(String userId, String miniAppId, String id) async {
    final db = await _database;
    return (await db.delete(
          _table,
          where: 'user_id = ? AND mini_app_id = ? AND id = ?',
          whereArgs: [userId, miniAppId, id],
        )) >
        0;
  }

  @override
  Future<int> clear({String? userId, String? miniAppId}) async {
    final db = await _database;
    if (userId == null && miniAppId == null) {
      return db.delete(_table);
    }
    return db.delete(
      _table,
      where: [
        if (userId != null) 'user_id = ?',
        if (miniAppId != null) 'mini_app_id = ?',
      ].join(' AND '),
      whereArgs: [if (userId != null) userId, if (miniAppId != null) miniAppId],
    );
  }
}

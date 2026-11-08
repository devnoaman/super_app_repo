import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Remembers which catalog permissions a user allowed a mini app to use,
/// so the consent sheet is shown once. Revoke from your settings screen.
abstract class PermissionConsentStore {
  Future<bool> granted(String userId, String miniAppId, String permission);
  Future<void> grant(String userId, String miniAppId, String permission);

  /// Revokes one permission, leaving the mini app's other grants in place.
  Future<void> revokeOne(String userId, String miniAppId, String permission);

  /// Revokes one mini app's permissions, or every mini app's for [userId].
  Future<void> revoke(String userId, {String? miniAppId});
}

/// Default [PermissionConsentStore]: one SQLite table in the databases folder.
class SqlitePermissionConsentStore implements PermissionConsentStore {
  SqlitePermissionConsentStore({DatabaseFactory? factory, String? path})
    : _factory = factory,
      _path = path;

  final DatabaseFactory? _factory;
  final String? _path;
  Future<Database>? _db;

  static const _table = 'permission_consent';

  Future<Database> get _database => _db ??= _open();

  Future<Database> _open() async {
    final factory = _factory ?? databaseFactory;
    final path =
        _path ??
        p.join(
          await factory.getDatabasesPath(),
          'super_app_permission_consent.db',
        );
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => db.execute('''
          CREATE TABLE $_table (
            user_id TEXT NOT NULL,
            mini_app_id TEXT NOT NULL,
            permission TEXT NOT NULL,
            granted_at INTEGER NOT NULL,
            PRIMARY KEY (user_id, mini_app_id, permission)
          )'''),
      ),
    );
  }

  @override
  Future<bool> granted(
    String userId,
    String miniAppId,
    String permission,
  ) async {
    final rows = await (await _database).query(
      _table,
      columns: ['permission'],
      where: 'user_id = ? AND mini_app_id = ? AND permission = ?',
      whereArgs: [userId, miniAppId, permission],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  @override
  Future<void> grant(
    String userId,
    String miniAppId,
    String permission,
  ) async {
    await (await _database).insert(_table, {
      'user_id': userId,
      'mini_app_id': miniAppId,
      'permission': permission,
      'granted_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> revokeOne(
    String userId,
    String miniAppId,
    String permission,
  ) async {
    await (await _database).delete(
      _table,
      where: 'user_id = ? AND mini_app_id = ? AND permission = ?',
      whereArgs: [userId, miniAppId, permission],
    );
  }

  @override
  Future<void> revoke(String userId, {String? miniAppId}) async {
    await (await _database).delete(
      _table,
      where: miniAppId == null
          ? 'user_id = ?'
          : 'user_id = ? AND mini_app_id = ?',
      whereArgs: [userId, ?miniAppId],
    );
  }
}

class InMemoryPermissionConsentStore implements PermissionConsentStore {
  final _granted = <String, Set<String>>{};

  String _key(String userId, String miniAppId) => '$userId/$miniAppId';

  @override
  Future<bool> granted(
    String userId,
    String miniAppId,
    String permission,
  ) async => _granted[_key(userId, miniAppId)]?.contains(permission) ?? false;

  @override
  Future<void> grant(
    String userId,
    String miniAppId,
    String permission,
  ) async => (_granted[_key(userId, miniAppId)] ??= {}).add(permission);

  @override
  Future<void> revokeOne(
    String userId,
    String miniAppId,
    String permission,
  ) async => _granted[_key(userId, miniAppId)]?.remove(permission);

  @override
  Future<void> revoke(String userId, {String? miniAppId}) async =>
      _granted.removeWhere(
        (k, _) => miniAppId == null
            ? k.startsWith('$userId/')
            : k == _key(userId, miniAppId),
      );
}

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Remembers which scopes a user allowed a mini app to sign in with, so the
/// consent sheet is shown once. Revoke from your settings screen.
abstract class AuthConsentStore {
  Future<Set<String>> granted(String userId, String miniAppId);
  Future<void> grant(String userId, String miniAppId, Iterable<String> scopes);

  /// Revokes one mini app's consent, or every mini app's for [userId].
  Future<void> revoke(String userId, {String? miniAppId});
}

/// Default [AuthConsentStore]: one SQLite table in the databases folder.
class SqliteAuthConsentStore implements AuthConsentStore {
  /// [factory] and [path] are for tests.
  SqliteAuthConsentStore({DatabaseFactory? factory, String? path})
    : _factory = factory,
      _path = path;

  final DatabaseFactory? _factory;
  final String? _path;
  Future<Database>? _db;

  static const _table = 'auth_consent';

  Future<Database> get _database => _db ??= _open();

  Future<Database> _open() async {
    final factory = _factory ?? databaseFactory;
    final path =
        _path ??
        p.join(await factory.getDatabasesPath(), 'super_app_auth_consent.db');
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => db.execute('''
          CREATE TABLE $_table (
            user_id TEXT NOT NULL,
            mini_app_id TEXT NOT NULL,
            scope TEXT NOT NULL,
            granted_at INTEGER NOT NULL,
            PRIMARY KEY (user_id, mini_app_id, scope)
          )'''),
      ),
    );
  }

  @override
  Future<Set<String>> granted(String userId, String miniAppId) async {
    final rows = await (await _database).query(
      _table,
      columns: ['scope'],
      where: 'user_id = ? AND mini_app_id = ?',
      whereArgs: [userId, miniAppId],
    );
    return {for (final r in rows) r['scope'] as String};
  }

  @override
  Future<void> grant(
    String userId,
    String miniAppId,
    Iterable<String> scopes,
  ) async {
    final db = await _database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final batch = db.batch();
    // The empty scope records consent to identity alone.
    for (final scope in {'', ...scopes}) {
      batch.insert(_table, {
        'user_id': userId,
        'mini_app_id': miniAppId,
        'scope': scope,
        'granted_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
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

/// In-memory [AuthConsentStore]; for tests and previews.
class InMemoryAuthConsentStore implements AuthConsentStore {
  final _granted = <String, Set<String>>{};

  String _key(String userId, String miniAppId) => '$userId/$miniAppId';

  @override
  Future<Set<String>> granted(String userId, String miniAppId) async => {
    ...?_granted[_key(userId, miniAppId)],
  };

  @override
  Future<void> grant(
    String userId,
    String miniAppId,
    Iterable<String> scopes,
  ) async => (_granted[_key(userId, miniAppId)] ??= {}).addAll({'', ...scopes});

  @override
  Future<void> revoke(String userId, {String? miniAppId}) async =>
      _granted.removeWhere(
        (k, _) => miniAppId == null
            ? k.startsWith('$userId/')
            : k == _key(userId, miniAppId),
      );
}

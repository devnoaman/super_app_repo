import 'package:super_app_common/super_app_common.dart';

/// One scheduled item, scoped to the signed-in user and the mini app that
/// asked for it.
class AlarmRecord {
  const AlarmRecord({
    required this.userId,
    required this.miniAppId,
    required this.notificationId,
    required this.alarm,
  });

  final String userId;
  final String miniAppId;
  final int notificationId;
  final ScheduledAlarm alarm;
}

abstract class AlarmStorage {
  Future<void> put(AlarmRecord record);

  Future<AlarmRecord?> get(String userId, String miniAppId, String id);

  /// Soonest first.
  Future<List<AlarmRecord>> list({String? userId, String? miniAppId});

  Future<int> count(String userId, String miniAppId);

  Future<bool> delete(String userId, String miniAppId, String id);

  Future<int> clear({String? userId, String? miniAppId});
}

class InMemoryAlarmStorage implements AlarmStorage {
  final _records = <(String, String, String), AlarmRecord>{};

  @override
  Future<void> put(AlarmRecord record) async =>
      _records[(record.userId, record.miniAppId, record.alarm.id)] = record;

  @override
  Future<AlarmRecord?> get(String userId, String miniAppId, String id) async =>
      _records[(userId, miniAppId, id)];

  @override
  Future<List<AlarmRecord>> list({String? userId, String? miniAppId}) async {
    final items =
        _records.values
            .where(
              (r) =>
                  (userId == null || r.userId == userId) &&
                  (miniAppId == null || r.miniAppId == miniAppId),
            )
            .toList()
          ..sort((a, b) => a.alarm.at.compareTo(b.alarm.at));
    return items;
  }

  @override
  Future<int> count(String userId, String miniAppId) async =>
      (await list(userId: userId, miniAppId: miniAppId)).length;

  @override
  Future<bool> delete(String userId, String miniAppId, String id) async =>
      _records.remove((userId, miniAppId, id)) != null;

  @override
  Future<int> clear({String? userId, String? miniAppId}) async {
    final before = _records.length;
    _records.removeWhere(
      (_, r) =>
          (userId == null || r.userId == userId) &&
          (miniAppId == null || r.miniAppId == miniAppId),
    );
    return before - _records.length;
  }
}

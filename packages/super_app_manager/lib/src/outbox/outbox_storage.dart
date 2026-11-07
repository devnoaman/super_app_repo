import 'package:super_app_common/super_app_common.dart';

/// A queued request with what's needed to send it, scoped to the signed-in
/// user and the mini app that queued it (derived by the host).
class OutboxEntry {
  const OutboxEntry({
    required this.userId,
    required this.miniAppId,
    required this.item,
    required this.headers,
    required this.maxAttempts,
    this.body,
  });

  final String userId;
  final String miniAppId;
  final OutboxItem item;
  final Map<String, String> headers;
  final String? body;
  final int maxAttempts;

  OutboxEntry withItem(OutboxItem item) => OutboxEntry(
    userId: userId,
    miniAppId: miniAppId,
    item: item,
    headers: headers,
    body: body,
    maxAttempts: maxAttempts,
  );
}

/// Where the host keeps the outbox. Implement it to store requests
/// elsewhere (e.g. encrypted, since headers can hold tokens) and set
/// `SuperAppOutbox.storage`.
abstract class OutboxStorage {
  /// Inserts, or replaces the entry with the same user, mini app and id.
  Future<void> put(OutboxEntry entry);

  Future<OutboxEntry?> get(String userId, String miniAppId, String id);

  /// Oldest first. Filters are combined.
  Future<List<OutboxEntry>> list({
    String? userId,
    String? miniAppId,
    String? service,
    OutboxStatus? status,
  });

  Future<int> countPending(String userId, String miniAppId);

  Future<bool> delete(String userId, String miniAppId, String id);

  /// Deletes entries matching all given filters. Host logout uses
  /// [SuperAppHost.signOut]. Returns the count.
  Future<int> clear({
    String? userId,
    String? miniAppId,
    OutboxStatus? status,
    DateTime? updatedBefore,
  });
}

/// For tests, or hosts that don't want requests to survive a restart.
class InMemoryOutboxStorage implements OutboxStorage {
  final _entries = <(String, String, String), OutboxEntry>{};

  @override
  Future<void> put(OutboxEntry entry) async =>
      _entries[(entry.userId, entry.miniAppId, entry.item.id)] = entry;

  @override
  Future<OutboxEntry?> get(String userId, String miniAppId, String id) async =>
      _entries[(userId, miniAppId, id)];

  @override
  Future<List<OutboxEntry>> list({
    String? userId,
    String? miniAppId,
    String? service,
    OutboxStatus? status,
  }) async =>
      _entries.values
          .where(
            (e) =>
                (userId == null || e.userId == userId) &&
                (miniAppId == null || e.miniAppId == miniAppId) &&
                (service == null || e.item.service == service) &&
                (status == null || e.item.status == status),
          )
          .toList()
        ..sort((a, b) => a.item.createdAt.compareTo(b.item.createdAt));

  @override
  Future<int> countPending(String userId, String miniAppId) async =>
      (await list(
        userId: userId,
        miniAppId: miniAppId,
        status: OutboxStatus.pending,
      )).length;

  @override
  Future<bool> delete(String userId, String miniAppId, String id) async =>
      _entries.remove((userId, miniAppId, id)) != null;

  @override
  Future<int> clear({
    String? userId,
    String? miniAppId,
    OutboxStatus? status,
    DateTime? updatedBefore,
  }) async {
    final before = _entries.length;
    _entries.removeWhere(
      (_, e) =>
          (userId == null || e.userId == userId) &&
          (miniAppId == null || e.miniAppId == miniAppId) &&
          (status == null || e.item.status == status) &&
          (updatedBefore == null || e.item.updatedAt.isBefore(updatedBefore)),
    );
    return before - _entries.length;
  }
}

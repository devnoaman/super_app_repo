import 'package:super_app_common/super_app_common.dart';

/// Whose drafts: the signed-in user and the mini app they were saved from.
/// Always derived by the host, never taken from a mini app's request.
class DraftScope {
  const DraftScope({required this.userId, required this.miniAppId});
  final String userId;
  final String miniAppId;

  @override
  bool operator ==(Object other) =>
      other is DraftScope &&
      other.userId == userId &&
      other.miniAppId == miniAppId;

  @override
  int get hashCode => Object.hash(userId, miniAppId);
}

/// Where the host keeps drafts. Implement it to store drafts elsewhere
/// (encrypted, synced to a server, ...) and set `SuperAppDrafts.storage`.
///
/// Expired drafts must never be returned.
abstract class DraftStorage {
  Future<void> put(DraftScope scope, Draft draft);

  Future<Draft?> get(DraftScope scope, String service, String id);

  /// Newest first.
  Future<List<DraftInfo>> list(DraftScope scope, {String? service});

  Future<int> count(DraftScope scope);

  Future<bool> delete(DraftScope scope, String service, String id);

  /// Deletes every draft matching all given filters. Host logout uses
  /// [SuperAppHost.signOut]; pass `miniAppId` when a mini app is removed.
  /// Returns the count.
  Future<int> clear({String? userId, String? miniAppId, String? service});
}

/// Keeps drafts in memory only; for tests and previews.
class InMemoryDraftStorage implements DraftStorage {
  final _drafts = <(DraftScope, String, String), Draft>{};

  Iterable<MapEntry<(DraftScope, String, String), Draft>> get _live {
    final now = DateTime.now();
    _drafts.removeWhere((_, d) => d.expiresAt?.isBefore(now) ?? false);
    return _drafts.entries;
  }

  @override
  Future<void> put(DraftScope scope, Draft draft) async =>
      _drafts[(scope, draft.service, draft.id)] = draft;

  @override
  Future<Draft?> get(DraftScope scope, String service, String id) async {
    _live;
    return _drafts[(scope, service, id)];
  }

  @override
  Future<List<DraftInfo>> list(DraftScope scope, {String? service}) async => [
    for (final e in _live)
      if (e.key.$1 == scope && (service == null || e.key.$2 == service))
        e.value,
  ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  @override
  Future<int> count(DraftScope scope) async =>
      _live.where((e) => e.key.$1 == scope).length;

  @override
  Future<bool> delete(DraftScope scope, String service, String id) async =>
      _drafts.remove((scope, service, id)) != null;

  @override
  Future<int> clear({
    String? userId,
    String? miniAppId,
    String? service,
  }) async {
    final before = _drafts.length;
    _drafts.removeWhere(
      (key, _) =>
          (userId == null || key.$1.userId == userId) &&
          (miniAppId == null || key.$1.miniAppId == miniAppId) &&
          (service == null || key.$2 == service),
    );
    return before - _drafts.length;
  }
}

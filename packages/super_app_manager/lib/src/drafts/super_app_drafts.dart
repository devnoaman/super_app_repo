import 'draft_storage.dart';
import 'sqlite_draft_storage.dart';

/// Caps that protect the host from one mini app filling the device.
class DraftLimits {
  const DraftLimits({
    this.maxDraftBytes = 512 * 1024,
    this.maxDraftsPerMiniApp = 200,
    this.maxKeyLength = 128,
  });

  /// Size of a draft's JSON-encoded data. Store files with `saveFile` and
  /// keep only their name in the draft.
  final int maxDraftBytes;

  /// Per user and mini app, across all its services.
  final int maxDraftsPerMiniApp;

  /// For `service` and `id`.
  final int maxKeyLength;
}

/// Host-side drafts setup, and the hooks a host needs around accounts:
///
/// ```dart
/// SuperAppDrafts.storage = MyEncryptedDraftStorage(); // optional
/// await SuperAppDrafts.storage.clear(userId: user.id); // on logout
/// await SuperAppDrafts.storage.clear(miniAppId: app.id); // app removed
/// ```
abstract final class SuperAppDrafts {
  static DraftStorage storage = SqliteDraftStorage();
  static DraftLimits limits = const DraftLimits();
}

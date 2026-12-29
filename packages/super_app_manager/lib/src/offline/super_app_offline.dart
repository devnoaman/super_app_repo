import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:super_app_manager/src/mini_app_entity/mini_app_entity.dart';
import 'package:super_app_manager/src/offline/mini_app_bundle_server.dart';
import 'package:super_app_manager/src/offline/offline_bundle_store.dart';
import 'package:super_app_manager/src/offline/super_app_connectivity.dart';

/// Offline support for mini apps.
///
/// A catalog `offline` zip is installed as before. Mini apps without one
/// are packed from their live [MiniAppEntity.url] when that WebView is
/// parked. An online open uses that URL, unless the host set [openInstalled].
/// Offline, the installed copy is what opens.
abstract final class SuperAppOffline {
  static OfflineBundleStore store = OfflineBundleStore();

  /// Lets an online open start from the copy already on the phone, with no
  /// download to wait for. A newer pack is fetched behind it, for the next
  /// open. Null, the default, always opens the URL when online.
  ///
  /// Asked only for a mini app whose catalog entry declares an `offline`
  /// pack, so taking the pack out of the catalog sends everyone back to the
  /// URL. `kept` may be older than that pack: answer false when such a copy
  /// no longer fits the servers the mini app talks to, and it opens from its
  /// URL.
  ///
  /// A copy that does not start is left for the URL (see
  /// `KeptCopyWatch.timeout`), and not used online again for a day once it is
  /// known to be broken.
  static bool Function(MiniAppEntity miniApp, InstalledBundle kept)?
  openInstalled;

  /// Decides where [miniApp] loads from:
  ///
  /// * a validated internet connection: from its URL, so the WebView streams
  ///   the page, or from the installed bundle when [openInstalled] allows it.
  ///   A missing or stale bundle is installed in the background;
  /// * no internet: from the installed bundle, if any.
  ///
  /// Returns `null` to load from the mini app's URL. A local dev server is
  /// always loaded from its URL.
  static Future<MiniAppBundleServer?> prepare(MiniAppEntity miniApp) async {
    if (_devServer(miniApp.url)) return null;

    final packed = miniApp.offline;
    final online = await SuperAppConnectivity.check();
    InstalledBundle? installed;
    try {
      // Online, the catalog version decides whether a download is due.
      // Offline, the newest pack already on the phone is the one that runs.
      installed = await store.installed(
        miniApp.id,
        version: online ? packed?.version : null,
      );
    } catch (e) {
      debugPrint('SuperAppOffline: reading ${miniApp.id} failed: $e');
    }
    final where = await store.describe(miniApp.id);
    debugPrint(
      'SuperAppOffline ${miniApp.id} online=$online '
      'installed=${installed?.version ?? 'none'} '
      'catalog=${packed?.version ?? 'none'} $where',
    );
    if (online) {
      final stale =
          packed != null &&
          (installed == null || installed.version != packed.version);
      if (stale) unawaited(install(miniApp));
      // Refresh a captured live site without blocking the open page.
      if (packed == null && installed != null) unawaited(capture(miniApp));
      if (packed == null || installed == null) return null;
      return await _opensOnline(miniApp, installed)
          ? MiniAppBundleServer(installed)
          : null;
    }
    return installed == null ? null : MiniAppBundleServer(installed);
  }

  static Future<bool> _opensOnline(
    MiniAppEntity miniApp,
    InstalledBundle kept,
  ) async {
    final allowed = openInstalled;
    if (allowed == null) return false;
    try {
      return !await store.isBroken(kept) && allowed(miniApp, kept);
    } catch (e) {
      debugPrint('SuperAppOffline: asking about ${miniApp.id} failed: $e');
      return false;
    }
  }

  /// Installs [miniApp]'s catalog zip; returns `null` (and logs) on failure.
  static Future<InstalledBundle?> install(MiniAppEntity miniApp) async {
    final bundle = miniApp.offline;
    if (bundle == null) return null;
    try {
      return await store.install(miniApp.id, bundle);
    } catch (e) {
      debugPrint('SuperAppOffline: installing ${miniApp.id} failed: $e');
      return null;
    }
  }

  /// Packs [miniApp] from its live URL (or its catalog zip) onto disk.
  static Future<InstalledBundle?> capture(MiniAppEntity miniApp) async {
    if (miniApp.offline != null) return install(miniApp);
    if (_devServer(miniApp.url)) return null;
    try {
      return await store.capture(miniApp.id, Uri.parse(miniApp.url));
    } catch (e) {
      debugPrint('SuperAppOffline: capturing ${miniApp.id} failed: $e');
      return null;
    }
  }

  /// Installs catalog zips ahead of time (e.g. after loading the catalog) so
  /// those mini apps open offline even before their first launch. Live
  /// capture happens on first open instead.
  static Future<void> preload(Iterable<MiniAppEntity> miniApps) =>
      Future.wait(miniApps.where((m) => m.offline != null).map(install));

  static bool _devServer(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    return host == 'localhost' || host == '127.0.0.1' || host == '10.0.2.2';
  }
}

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
/// parked. An online open always uses that URL. The installed copy is for
/// when the phone is offline.
abstract final class SuperAppOffline {
  static OfflineBundleStore store = OfflineBundleStore();

  /// Decides where [miniApp] loads from:
  ///
  /// * a validated internet connection: from its URL, so the WebView streams
  ///   the page. A missing or stale bundle is installed in the background;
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
      return null;
    }
    return installed == null ? null : MiniAppBundleServer(installed);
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

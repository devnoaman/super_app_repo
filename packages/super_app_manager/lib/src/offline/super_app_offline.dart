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
/// parked; later cold starts serve that copy from disk.
abstract final class SuperAppOffline {
  static OfflineBundleStore store = OfflineBundleStore();

  /// Decides where [miniApp] loads from:
  ///
  /// * a matching bundle is installed: from disk, online or not;
  /// * online but not installed yet: from its URL (packed once parked);
  /// * offline: from the newest installed version, if any.
  ///
  /// Returns `null` to load from the mini app's URL.
  static Future<MiniAppBundleServer?> prepare(MiniAppEntity miniApp) async {
    if (_devServer(miniApp.url)) return null;

    final packed = miniApp.offline;
    InstalledBundle? installed;
    try {
      installed = await store.installed(
        miniApp.id,
        version: packed?.version,
      );
    } catch (e) {
      debugPrint('SuperAppOffline: reading ${miniApp.id} failed: $e');
    }
    if (packed != null &&
        installed != null &&
        installed.version == packed.version) {
      return MiniAppBundleServer(installed);
    }
    if (packed == null && installed != null) {
      if (await SuperAppConnectivity.check()) {
        unawaited(capture(miniApp));
      }
      return MiniAppBundleServer(installed);
    }

    if (await SuperAppConnectivity.check()) {
      if (packed != null) unawaited(install(miniApp));
      // Live capture starts when that WebView is parked, so it doesn't
      // compete with the open page for memory (which drops keep-alive).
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

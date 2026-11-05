import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:super_app_manager/src/mini_app_entity/mini_app_entity.dart';
import 'package:super_app_manager/src/offline/mini_app_bundle_server.dart';
import 'package:super_app_manager/src/offline/offline_bundle_store.dart';
import 'package:super_app_manager/src/offline/super_app_connectivity.dart';

/// Offline support for mini apps that declare [MiniAppEntity.offline].
abstract final class SuperAppOffline {
  static OfflineBundleStore store = OfflineBundleStore();

  /// Decides where [miniApp] loads from:
  ///
  /// * the declared version is installed: from disk, online or not;
  /// * online but not installed yet: from its URL, installing in the
  ///   background for next time;
  /// * offline: from the newest installed version, if any.
  ///
  /// Returns `null` to load from the mini app's URL.
  static Future<MiniAppBundleServer?> prepare(MiniAppEntity miniApp) async {
    final bundle = miniApp.offline;
    if (bundle == null) return null;

    InstalledBundle? installed;
    try {
      installed = await store.installed(miniApp.id, version: bundle.version);
    } catch (e) {
      debugPrint('SuperAppOffline: reading ${miniApp.id} failed: $e');
    }
    if (installed != null && installed.version == bundle.version) {
      return MiniAppBundleServer(installed);
    }

    if (await SuperAppConnectivity.check()) {
      unawaited(install(miniApp));
      return null;
    }
    return installed == null ? null : MiniAppBundleServer(installed);
  }

  /// Installs [miniApp]'s bundle; returns `null` (and logs) on failure.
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

  /// Installs bundles ahead of time (e.g. after loading the catalog) so
  /// these mini apps open offline even before their first launch.
  static Future<void> preload(Iterable<MiniAppEntity> miniApps) =>
      Future.wait(miniApps.where((m) => m.offline != null).map(install));
}

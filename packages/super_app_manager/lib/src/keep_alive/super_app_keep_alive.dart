import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../debug/bridge_debugger.dart';
import '../mini_app_entity/mini_app_entity.dart';
import '../offline/mini_app_bundle_server.dart';

/// Keeps closed mini apps running for a while, so reopening one is instant
/// and it comes back where the user left it.
///
/// A parked mini app is only reused for the same user and the same catalog
/// entry; anything else starts fresh. Parked mini apps get
/// `VisibilityChangedEvent(false)` and can't show UI (scanner, pickers,
/// consent) until they are reopened.
abstract final class SuperAppKeepAlive {
  /// How long a closed mini app keeps running. [Duration.zero] turns
  /// keep-alive off.
  static Duration duration = const Duration(minutes: 3);

  /// Most mini apps kept at once; the longest-parked one goes first. Each
  /// costs a WebView's memory (roughly 50–150 MB).
  static int maxEntries = 3;

  static bool get enabled => duration > Duration.zero && maxEntries > 0;

  /// Whether [miniAppId] is parked right now.
  static bool isParked(String miniAppId) =>
      KeepAliveRegistry._parked.containsKey(miniAppId);

  /// Stops parked mini apps: one, or all. [SuperAppHost.signOut] already
  /// does this; the previous user's session is still in a parked page.
  static Future<void> clear({String? miniAppId}) => miniAppId == null
      ? KeepAliveRegistry.clearAll()
      : KeepAliveRegistry.evict(miniAppId);
}

/// A closed mini app whose WebView is still running.
class ParkedMiniApp {
  ParkedMiniApp({
    required this.miniApp,
    required this.userId,
    required this.keepAlive,
    required this.bundleServer,
    this.isScrolled = false,
  });

  final MiniAppEntity miniApp;
  final String userId;
  final InAppWebViewKeepAlive keepAlive;
  final MiniAppBundleServer? bundleServer;

  /// The page only reports its scrolled state when it changes, so the host's
  /// app bar has to remember it across a park.
  final bool isScrolled;
  Timer? _expiry;
}

/// Used by `MiniAppHostScreen`; hosts use [SuperAppKeepAlive].
abstract final class KeepAliveRegistry {
  // Insertion-ordered: the first entry has been parked longest.
  static final _parked = <String, ParkedMiniApp>{};
  static final _held = <String>{};
  static _MemoryPressureObserver? _observer;

  static bool isHeld(String miniAppId) => _held.contains(miniAppId);

  /// Stops keep-alive expiry for [miniAppId] (a live call).
  static void hold(String miniAppId) {
    _held.add(miniAppId);
    _parked[miniAppId]?._expiry?.cancel();
    _parked[miniAppId]?._expiry = null;
  }

  /// Restores normal expiry if [miniAppId] is parked.
  static void releaseHold(String miniAppId) {
    _held.remove(miniAppId);
    _armExpiry(miniAppId);
  }

  static void releaseAllHolds() {
    final ids = _held.toList();
    _held.clear();
    for (final id in ids) {
      _armExpiry(id);
    }
  }

  static void _armExpiry(String miniAppId) {
    final parked = _parked[miniAppId];
    if (parked == null || isHeld(miniAppId)) return;
    parked._expiry?.cancel();
    parked._expiry = Timer(
      SuperAppKeepAlive.duration,
      () => evict(miniAppId),
    );
  }

  /// The parked [miniApp], if it can be reused for [userId]; it is no longer
  /// parked afterwards. A stale one (other user, changed catalog entry) is
  /// disposed.
  static ParkedMiniApp? take(MiniAppEntity miniApp, String userId) {
    final parked = _parked.remove(miniApp.id);
    if (parked == null) return null;
    parked._expiry?.cancel();
    if (parked.userId != userId || parked.miniApp != miniApp) {
      _dispose(parked, 'stale');
      return null;
    }
    BridgeDebugger.logLoad(miniApp.name, 'reusing kept-alive WebView');
    return parked;
  }

  static void park(ParkedMiniApp parked) {
    final id = parked.miniApp.id;
    final previous = _parked.remove(id);
    if (previous != null) _dispose(previous, 'replaced');
    _parked[id] = parked;
    if (!isHeld(id)) {
      parked._expiry = Timer(SuperAppKeepAlive.duration, () => evict(id));
    }
    while (_parked.length > SuperAppKeepAlive.maxEntries) {
      String? victim;
      for (final parkedId in _parked.keys) {
        if (!isHeld(parkedId)) {
          victim = parkedId;
          break;
        }
      }
      if (victim == null) break;
      _dispose(_parked.remove(victim)!, 'over limit');
    }
    _observer ??= _MemoryPressureObserver()..attach();
    BridgeDebugger.logLoad(
      parked.miniApp.name,
      isHeld(id)
          ? 'kept alive for a call'
          : 'kept alive for ${SuperAppKeepAlive.duration.inSeconds}s',
    );
  }

  static Future<void> evict(String miniAppId, [String reason = 'expired']) {
    if (reason == 'expired' && isHeld(miniAppId)) return Future.value();
    final parked = _parked.remove(miniAppId);
    return parked == null ? Future.value() : _dispose(parked, reason);
  }

  static Future<void> clearAll([String reason = 'cleared']) async {
    final all = _parked.values.toList();
    _parked.clear();
    if (reason != 'dropped on memory pressure') _held.clear();
    await Future.wait(all.map((p) => _dispose(p, reason)));
  }

  /// Releases a WebView that is not (or no longer) parked.
  static Future<void> release(InAppWebViewKeepAlive keepAlive) async {
    try {
      await InAppWebViewController.disposeKeepAlive(keepAlive);
    } catch (e) {
      debugPrint('SuperAppKeepAlive: dispose failed: $e');
    }
  }

  static Future<void> _dispose(ParkedMiniApp parked, String reason) {
    parked._expiry?.cancel();
    BridgeDebugger.logLoad(parked.miniApp.name, 'kept-alive WebView $reason');
    return release(parked.keepAlive);
  }
}

class _MemoryPressureObserver with WidgetsBindingObserver {
  void attach() => WidgetsBinding.instance.addObserver(this);

  @override
  void didHaveMemoryPressure() {
    final drop = KeepAliveRegistry._parked.keys
        .where((id) => !KeepAliveRegistry.isHeld(id))
        .toList();
    for (final id in drop) {
      KeepAliveRegistry.evict(id, 'dropped on memory pressure');
    }
  }
}

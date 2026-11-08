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

  /// Drops the "keep this prepared" mark. The page then expires normally.
  static void unpin(String miniAppId) => KeepAliveRegistry.unpin(miniAppId);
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
  static final _pinned = <String>{};
  static _MemoryPressureObserver? _observer;

  static bool isHeld(String miniAppId) => _held.contains(miniAppId);

  static bool isPinned(String miniAppId) => _pinned.contains(miniAppId);

  /// Keeps [miniAppId] past the normal expiry. Used for pages prepared
  /// before the user opens them. Memory pressure can still drop it.
  static void pin(String miniAppId) {
    _pinned.add(miniAppId);
    _parked[miniAppId]?._expiry?.cancel();
    _parked[miniAppId]?._expiry = null;
  }

  static void unpin(String miniAppId) {
    if (!_pinned.remove(miniAppId)) return;
    _armExpiry(miniAppId);
  }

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
    final sameUser = parked.userId == userId;
    // Answering navigates here while the catalog object may have changed.
    // Dropping the page then starts a cold load that sits on the host
    // loader and loses the call. A live call keeps the running page.
    final keepForCall = sameUser && isHeld(miniApp.id);
    if (!sameUser || (parked.miniApp != miniApp && !keepForCall)) {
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
    if (!isHeld(id) && !isPinned(id)) {
      parked._expiry = Timer(SuperAppKeepAlive.duration, () => evict(id));
    }
    while (_parked.length > SuperAppKeepAlive.maxEntries) {
      String? victim;
      for (final parkedId in _parked.keys) {
        if (!isHeld(parkedId) && !isPinned(parkedId)) {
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
          : isPinned(id)
          ? 'kept ready to open'
          : 'kept alive for ${SuperAppKeepAlive.duration.inSeconds}s',
    );
  }

  static Future<void> evict(String miniAppId, [String reason = 'expired']) {
    if (reason == 'expired' && (isHeld(miniAppId) || isPinned(miniAppId))) {
      return Future.value();
    }
    _pinned.remove(miniAppId);
    final parked = _parked.remove(miniAppId);
    HostUiGate.notify();
    return parked == null ? Future.value() : _dispose(parked, reason);
  }

  static Future<void> clearAll([String reason = 'cleared']) async {
    final all = _parked.values.toList();
    _parked.clear();
    _pinned.clear();
    if (reason != 'dropped on memory pressure') _held.clear();
    HostUiGate.notify();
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

/// Wakes shell calls that are waiting until a mini app is on screen.
abstract final class HostUiGate {
  static final _listeners = <VoidCallback>{};

  static void add(VoidCallback listener) => _listeners.add(listener);

  static void remove(VoidCallback listener) => _listeners.remove(listener);

  static void notify() {
    for (final listener in List<VoidCallback>.of(_listeners)) {
      listener();
    }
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

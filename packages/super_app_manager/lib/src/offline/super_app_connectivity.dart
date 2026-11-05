import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Whether the device has a network connection, shared by everything that
/// reacts to going offline (config pushed to mini apps, outbox replay,
/// offline bundle installs).
///
/// A connection doesn't guarantee a server is reachable; callers still
/// handle request failures.
abstract final class SuperAppConnectivity {
  static final _online = ValueNotifier<bool>(true);
  static bool _listening = false;
  static bool? _override;

  /// Starts as `true` until the first platform check completes; use
  /// [check] when the answer decides something.
  static ValueListenable<bool> get isOnline {
    _listen();
    return _online;
  }

  static Future<bool> check() async {
    if (_override != null) return _online.value;
    _listen();
    try {
      _update(await Connectivity().checkConnectivity());
    } catch (_) {}
    return _online.value;
  }

  static void _listen() {
    if (_listening || _override != null) return;
    _listening = true;
    final connectivity = Connectivity();
    connectivity.checkConnectivity().then(_update, onError: (_) {});
    connectivity.onConnectivityChanged.listen(_update, onError: (_) {});
  }

  static void _update(List<ConnectivityResult> results) {
    if (_override != null) return;
    _online.value = results.any((r) => r != ConnectivityResult.none);
  }

  /// Fixes the state, e.g. in tests or to simulate offline in debug.
  /// Pass `null` to follow the platform again.
  static void debugSetOnline(bool? online) {
    _override = online;
    if (online != null) {
      _online.value = online;
    } else {
      check();
    }
  }
}

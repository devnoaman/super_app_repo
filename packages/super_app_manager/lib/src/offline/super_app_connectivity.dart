import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Whether the device can reach the internet, shared by everything that
/// reacts to going offline (config pushed to mini apps, outbox replay,
/// offline bundle installs).
///
/// On Android a radio with signal bars is not enough: the active network
/// has to be validated. Callers still handle a server that does not answer.
abstract final class SuperAppConnectivity {
  static final _online = ValueNotifier<bool>(true);
  static bool _listening = false;
  static bool? _override;
  static const _validated = MethodChannel('super_app_manager/connectivity');

  /// Starts as `true` until the first platform check completes; use
  /// [check] when the answer decides something.
  static ValueListenable<bool> get isOnline {
    _listen();
    return _online;
  }

  static Future<bool> check() async {
    if (_override != null) return _online.value;
    _listen();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final validated = await _validated.invokeMethod<bool>(
          'hasValidatedInternet',
        );
        if (_override != null) return _online.value;
        _online.value = validated == true;
      } catch (_) {
        if (_override == null) _online.value = false;
      }
      return _online.value;
    }
    try {
      _update(await Connectivity().checkConnectivity());
    } catch (_) {
      if (_override == null) _online.value = false;
    }
    return _online.value;
  }

  static void _listen() {
    if (_listening || _override != null) return;
    _listening = true;
    final connectivity = Connectivity();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      connectivity.onConnectivityChanged.listen((_) {
        check();
      }, onError: (_) {});
      return;
    }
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

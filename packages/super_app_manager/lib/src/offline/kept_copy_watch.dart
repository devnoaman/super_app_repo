import 'dart:async';

import 'package:flutter/foundation.dart';

/// Notices that a page opened from the copy on the phone does not start, so
/// the host can open the mini app from its URL instead.
///
/// It must not take a slow phone for a broken copy. So the time runs from
/// [loadStarted], not from the opening: making the WebView can take longer
/// than the page. Time off screen does not count, nor does time in which the
/// app itself got no turn: a second that came late is one second, however
/// late it was.
class KeptCopyWatch {
  KeptCopyWatch({required this.onSilent});

  /// How long such a page may take to call the bridge once the WebView began
  /// loading it. Nothing is downloaded on the way.
  ///
  /// Keep it under `MiniAppHostController.handshakeTimeout`: after that the
  /// page is shown as it is, and no longer watched.
  static Duration timeout = const Duration(seconds: 15);

  static const _second = Duration(seconds: 1);

  final VoidCallback onSilent;

  Timer? _timer;
  bool _armed = false;
  bool _loading = false;
  bool _paused = false;

  /// A page from the copy is being opened.
  void arm() {
    stop();
    _armed = true;
  }

  /// The WebView began loading that page. Only the first counts: a page that
  /// keeps reloading itself is not a page that starts.
  void loadStarted() {
    if (!_armed || _loading) return;
    _loading = true;
    _run();
  }

  /// The app left the screen.
  void pause() {
    _paused = true;
    _timer?.cancel();
    _timer = null;
  }

  /// The app is back. The page gets the whole [timeout] again.
  void resume() {
    _paused = false;
    _run();
  }

  /// The page started, failed, or left.
  void stop() {
    _armed = false;
    _loading = false;
    _timer?.cancel();
    _timer = null;
  }

  void _run() {
    _timer?.cancel();
    _timer = null;
    if (!_armed || !_loading || _paused) return;
    var left = timeout.inSeconds;
    // A periodic timer that is late fires once, not once for each second.
    _timer = Timer.periodic(_second, (_) {
      if (--left > 0) return;
      _timer?.cancel();
      _timer = null;
      onSilent();
    });
  }
}

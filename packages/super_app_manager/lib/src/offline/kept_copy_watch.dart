import 'dart:async';

import 'package:flutter/foundation.dart';

/// Notices that a page opened from the copy on the phone does not start, so
/// the host can open the mini app from its URL instead.
///
/// Only time on screen counts: a phone that was locked while the page was
/// starting gets the whole [timeout] again.
class KeptCopyWatch {
  KeptCopyWatch({required this.onSilent});

  /// How long such a page may take to call the bridge. Nothing is downloaded
  /// on the way, so a page this late is not coming.
  ///
  /// Keep it under `MiniAppHostController.handshakeTimeout`, counted from the
  /// opening: after that the page is shown as it is, and no longer watched.
  static Duration timeout = const Duration(seconds: 15);

  final VoidCallback onSilent;

  Timer? _timer;
  bool _watching = false;

  void start() {
    _watching = true;
    resume();
  }

  /// The app left the screen.
  void pause() {
    _timer?.cancel();
    _timer = null;
  }

  void resume() {
    if (!_watching) return;
    _timer?.cancel();
    _timer = Timer(timeout, () {
      if (_watching) onSilent();
    });
  }

  /// The page started, failed, or left.
  void stop() {
    _watching = false;
    pause();
  }
}

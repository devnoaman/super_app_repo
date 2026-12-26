import 'dart:collection';
import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:super_app_common/super_app_common.dart';

class WebUserEvents {
  /// Defines [EventsHandler.hostMarker] before any page script runs.
  /// [launchRoute] must already be validated (`MiniAppDeepLink.normalizeRoute`).
  static UserScript hostMarker({String? hostId, String? launchRoute}) =>
      UserScript(
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        source:
            "window.${EventsHandler.hostMarker} = Object.freeze({ protocol: 1, "
            "host: ${jsonEncode(hostId)}, "
            "launchRoute: ${jsonEncode(launchRoute)} });",
      );

  /// Android WebView has no Permissions API. Plugins such as `geolocator_web`
  /// read `navigator.permissions` through a non-nullable `package:web` type,
  /// which only debug (DDC) builds check, so a debug mini app crashes before
  /// `main` without this stand-in. Every query answers `prompt`.
  static final permissionsStandIn = UserScript(
    injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
    source: """
      if (!('permissions' in navigator)) {
        Object.defineProperty(navigator, 'permissions', {
          configurable: true,
          value: Object.freeze({
            query: () => Promise.resolve({ state: 'prompt', onchange: null }),
          }),
        });
      }
    """,
  );

  static final all = UnmodifiableListView<UserScript>([
    // used to stringify objects in console.log, console.debug, console.info
    UserScript(
      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      source: """
          // Save the original console functions
          const originalLog = console.log;
          const originalDebug = console.debug; // dart.developer.log often uses this
          const originalInfo = console.info;
  
          // Function to safely stringify objects
          function parseArgs(args) {
            return Array.from(args).map(arg => {
              if (typeof arg === 'object' && arg !== null) {
                try {
                  return JSON.stringify(arg, null, 2); // The '2' makes it pretty-printed
                } catch (e) {
                  return '[Un-stringifiable Object]';
                }
              }
              return arg;
            });
          }
  
          // Override the console functions
          console.log = function() {
            originalLog.apply(console, parseArgs(arguments));
          };
          console.debug = function() {
            originalDebug.apply(console, parseArgs(arguments));
          };
          console.info = function() {
            originalInfo.apply(console, parseArgs(arguments));
          };
        """,
    ),
  ]);

  /// Tells the host when a Flutter web page has painted its first frame. The
  /// engine sends `flutter-first-frame` itself, so mini apps that are already
  /// published need no change.
  static final firstFrame = UserScript(
    injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
    source:
        """
window.addEventListener('flutter-first-frame', () => {
  window.${EventsHandler.firstFrameDrawn} = true;
  window.flutter_inappwebview?.callHandler?.('${EventsHandler.onFirstFrame}');
}, { once: true });
""",
  );

  /// `drawing` in a Flutter web page that has yet to paint, else `drawn`.
  /// `_flutter` is what its bootstrap script defines; any other page is taken
  /// as painted. Words, because iOS may answer a boolean with a number.
  static const awaitsFirstFrame =
      "typeof window._flutter === 'object' && "
      "window.${EventsHandler.firstFrameDrawn} !== true ? 'drawing' : 'drawn'";

  /// Tracks whether the page is scrolled and tells the host only when that
  /// flips. Sources, most reliable first:
  /// 1. the page reporting its offset (`ShellScrollReporter` in Flutter web
  ///    mini apps, whose canvas never scrolls the document);
  /// 2. real DOM scrolling (HTML mini apps);
  /// 3. an offset estimated from touch / wheel deltas.
  ///
  /// With [sendDeltas], raw deltas are also sent, batched per frame.
  static UserScript scrollTracking({required bool sendDeltas}) => UserScript(
    injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
    source:
        """
(() => {
  const send = (name, arg) =>
    window.flutter_inappwebview?.callHandler?.(name, arg);

  let reported = null, dom = null, estimate = 0, sent = null;

  function update() {
    const offset = reported ?? dom ?? estimate;
    const scrolled = offset > 1;
    if (scrolled === sent) return;
    sent = scrolled;
    send('${EventsHandler.onScrollState}', scrolled);
  }

  window.${EventsHandler.setScrollOffset} = (px) => {
    reported = Math.max(0, Number(px) || 0);
    update();
  };

  document.addEventListener('scroll', (e) => {
    const el = e.target instanceof Element ? e.target : document.scrollingElement;
    if (!el || el.scrollHeight <= el.clientHeight) return;
    dom = Math.max(0, el.scrollTop);
    update();
  }, { passive: true, capture: true });

  const sendDeltas = $sendDeltas;
  let dx = 0, dy = 0, frame = 0;
  function onDelta(x, y) {
    if (reported === null && dom === null) {
      estimate = Math.max(0, estimate + y);
      update();
    }
    if (!sendDeltas) return;
    dx += x; dy += y;
    frame ||= requestAnimationFrame(() => {
      send('${EventsHandler.onScroll}', { deltaX: dx, deltaY: dy });
      dx = dy = frame = 0;
    });
  }

  let lastX = 0, lastY = 0;
  window.addEventListener('touchstart', (e) => {
    lastX = e.touches[0].clientX;
    lastY = e.touches[0].clientY;
  }, { passive: true, capture: true });
  window.addEventListener('touchmove', (e) => {
    const t = e.touches[0];
    onDelta(lastX - t.clientX, lastY - t.clientY);
    lastX = t.clientX;
    lastY = t.clientY;
  }, { passive: true, capture: true });
  window.addEventListener('wheel', (e) => onDelta(e.deltaX, e.deltaY),
    { passive: true, capture: true });
})();
""",
  );
}

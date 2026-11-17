import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:super_app_common/super_app_common.dart';

import 'shell_operations.dart';
import 'shell_scroll_reporter.dart';

/// Where the mini app is running.
enum ShellRuntime {
  /// Inside a Super App's WebView: capabilities and config come from the host.
  superApp,

  /// A web build opened directly in a browser. There is no host: capability
  /// calls throw [ShellErrorCode.notSupported] and [ShellService.config]
  /// stays null, so use the app's own login, storage and pickers.
  browser,

  /// A native build running on its own; capabilities run in-process.
  native,
}

/// The mini app's connection to the shell (the Super App host, or the native
/// app itself when running standalone).
///
/// Operations go through [invoke] (or the typed shortcuts in
/// [ShellOperations], e.g. `await shell.pickImage()`), which returns the
/// result or throws [ShellException].
abstract class ShellService {
  static ShellService? _instance;

  /// The app's shell, registered by `getShellService` / `getPlatformShellService`.
  ///
  /// Lets feature packages reach the shell without the app passing it down:
  /// `await ShellService.instance.pickImage()`.
  static ShellService get instance =>
      _instance ??
      (throw StateError(
        'ShellService is not initialized. Call getShellService() '
        'in main() before using ShellService.instance.',
      ));

  /// Replaces the registered shell, e.g. with a fake in tests.
  static set instance(ShellService service) => _instance = service;

  /// The registered shell, or null before `getShellService` is called.
  static ShellService? get maybeInstance => _instance;

  /// Known at construction, before [isReady] completes.
  ShellRuntime get runtime;

  bool get isInSuperApp => runtime == ShellRuntime.superApp;

  /// The route the shell opened the mini app at (e.g. from a deep link), such
  /// as `/settings?tab=privacy`; null for a normal launch. Known at
  /// construction, so it can feed `MaterialApp(initialRoute: ...)`.
  ///
  /// While the mini app is open, later deep links arrive as [NavigateEvent]s
  /// on [events].
  String? get launchRoute => null;

  /// Whether the mini app can show a route the host asks for while it is
  /// open; the host is told the answer (`onNavigate` returns it). Null means
  /// every route is accepted, as before this existed. `MiniRouter` sets it
  /// from the app's `MiniLinks`.
  bool Function(String route)? routeGuard;

  /// Navigator of the running mini app. Host system back pops this first.
  static final navigatorKey = GlobalKey<NavigatorState>();

  /// Extra back handling after the navigator is empty (rare). Return true
  /// to consume the back.
  bool Function()? backHandler;

  /// Pops the top mini-app route. False when the stack is already at root,
  /// so the host should close the mini app.
  static bool popInApp() {
    final nav = navigatorKey.currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
      return true;
    }
    return maybeInstance?.backHandler?.call() ?? false;
  }

  /// Id of the super app hosting this mini app (e.g. `com.acme.bank`), for a
  /// mini app embedded in several super apps; null outside one or when the
  /// host doesn't set it.
  String? get hostId => null;

  /// Runs [capability] in the shell and returns its result.
  ///
  /// Throws [ShellException]; `e.isCancelled` when the user dismissed it.
  Future<Res> invoke<Req, Res>(
    ShellCapability<Req, Res> capability,
    Req request,
  );

  /// Host-pushed events. Results of the deprecated `request*` methods are
  /// also delivered here.
  Stream<ShellEvent> get events;

  /// Adds an event to [events].
  @protected
  void emitEvent(ShellEvent event);

  /// A future that completes when the bridge is ready.
  Future<void> get isReady;

  /// Cleans up resources.
  void dispose();

  /// Sends the legacy API key (`verifyApiKey`). Current hosts show the mini
  /// app on its first bridge call, which [ShellService] makes on start.
  @Deprecated(
    'Not needed by current hosts. Keep calling it only while some hosts '
    'still set `api_key` for this mini app.',
  )
  Future<void> verify();

  /// The latest [AppConfig] from the shell, or null until it is known
  /// (e.g. a web mini app opened outside the Super App).
  ///
  /// Fetched automatically once the bridge is ready and updated whenever the
  /// shell pushes a change, so widgets can rebuild with a
  /// `ValueListenableBuilder`.
  ValueListenable<AppConfig?> get config;

  /// Fetches the [AppConfig] from the native shell and updates [config].
  Future<AppConfig?> getConfiguration();

  /// Whether [debugUpdateConfig] has an effect. Only true for a mini app
  /// running standalone (native, no host) in debug mode; inside a host the
  /// host owns the config.
  bool get canDebugUpdateConfig;

  /// Locally changes [config] to simulate a host config push (e.g. theme or
  /// locale switch) while developing without a host.
  void debugUpdateConfig(AppConfig Function(AppConfig current) update);

  /// Tells the host how far the current page is scrolled (px), so it can
  /// style its app bar. Use [ShellScrollReporter] rather than calling this.
  void reportScrollOffset(double pixels) {}

  // --- Deprecated event-style API (results arrive on [events]) ---

  Future<void> _emitResult(Future<ShellEvent?> Function() run) async {
    try {
      final event = await run();
      if (event != null) emitEvent(event);
    } on ShellException catch (e) {
      emitEvent(ShellErrorEvent(e.isCancelled ? 'Cancelled' : e.message, e));
    }
  }

  @Deprecated('Use `await pickImage()`')
  Future<void> requestCamera() =>
      _emitResult(() async => PictureTakenEvent(await pickImage()));

  @Deprecated('Use `await scanQr()`')
  Future<void> requestScanner() =>
      _emitResult(() async => ScannerResultEvent(await scanQr()));

  @Deprecated('Use `await pickLocation()`')
  Future<void> requestLocation() => _emitResult(() async {
    final p = await pickLocation();
    return LocationUpdateEvent(p.latitude, p.longitude);
  });

  @Deprecated('Use `await saveFile()`')
  Future<void> requestFileSave(String suggestedFileName, Uint8List data) =>
      _emitResult(() async {
        try {
          await saveFile(suggestedFileName, data);
          return FileSaveResultEvent('success');
        } on ShellException catch (e) {
          return FileSaveResultEvent('error: ${e.code} ${e.message}'.trim());
        }
      });

  @Deprecated('Use `await openUri()`')
  Future<void> launchUri(Uri uri) =>
      _emitResult(() async => await openUri(uri) ? LaunchUriEvent(uri) : null);

  @Deprecated('Use `await share()`')
  Future<void> requestShare(
    String text,
    String? mimeType,
    String? subject,
    String? fileName,
    Uint8List? file,
  ) => _emitResult(() async {
    await share(
      text,
      mimeType: mimeType,
      subject: subject,
      fileName: fileName,
      bytes: file,
    );
    return null;
  });
}

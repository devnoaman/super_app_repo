import 'package:super_app_bridge/src/shell_service_interface.dart';
import 'package:super_app_bridge/src/shell_service_mobile.dart'
    if (dart.library.js_interop) 'package:super_app_bridge/src/shell_service_web.dart'
    as impl;

export 'package:super_app_bridge/src/shell_service_interface.dart';
export 'package:super_app_bridge/src/shell_operations.dart';
export 'package:super_app_bridge/src/shell_scroll_reporter.dart';
export 'package:super_app_bridge/src/mini_app_nav.dart';
export 'package:super_app_bridge/src/mini_links.dart';

/// Returns the correct platform-specific implementation of [ShellService].
///
/// On Web, returns [WebShellService].
/// On Mobile, returns [MobileShellService] (stub).
///
/// The service is also registered as [ShellService.instance].
ShellService getShellService({
  @Deprecated(
    'The host accepts mini apps without a key. Pass it only while some '
    'hosts still set `api_key` for this mini app.',
  )
  String? apiKey,
}) => ShellService.instance = impl.getShellService(apiKey: apiKey);

/// Where this build is running, without creating a shell; e.g. to pick a
/// login flow in `main()` before `getShellService`.
ShellRuntime detectShellRuntime() => impl.detectShellRuntime();

@Deprecated('Use getShellService()')
ShellService getPlatformShellService({String? apiKey}) =>
    // ignore: deprecated_member_use_from_same_package
    getShellService(apiKey: apiKey);

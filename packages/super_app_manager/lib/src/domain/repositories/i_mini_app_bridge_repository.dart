import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:super_app_common/super_app_common.dart';

import '../../mini_app_entity/mini_app_entity.dart';
import '../../models/mini_app_status.dart';

// This is the contract that the BLoC uses.
// It defines WHAT the bridge does, not HOW it does it.
abstract class IMiniAppBridgeRepository {
  /// [currentConfig] is read on every `getConfiguration` call, so the mini
  /// app always receives the latest config rather than the one at load time.
  Future<void> initialize({
    required InAppWebViewController controller,
    required Function(MiniAppStatus verificationStatus) onVerified,
    required MiniAppEntity miniApp,
    required AppConfig Function() currentConfig,
  });

  /// Pushes an updated [config] to a mini app that is already running.
  Future<void> pushConfig({
    required InAppWebViewController controller,
    required AppConfig config,
  });
}

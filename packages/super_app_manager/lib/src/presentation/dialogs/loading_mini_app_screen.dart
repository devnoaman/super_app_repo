import 'package:material_ui/material_ui.dart';
import 'package:super_app_manager/src/l10n/super_app_manager_strings.dart';
import 'package:super_app_manager/src/mini_app_entity/mini_app_entity.dart';

import '../host_chrome.dart';

class LoadingMiniAppScreen extends StatelessWidget {
  const LoadingMiniAppScreen({
    super.key,
    required this.miniApp,
    this.progress = 0,
    this.starting = false,
  });

  final MiniAppEntity miniApp;

  /// Page load from 0 to 1. Stays under 1 while the mini app engine starts.
  final double progress;

  /// The page file is in and the mini app is still drawing its first frame.
  final bool starting;

  @override
  Widget build(BuildContext context) {
    final strings = context.samStrings;
    return HostStatusPage(
      miniApp: miniApp,
      title: miniApp.name,
      message: starting ? strings.loadingStepEnvironment : strings.loading,
      fraction: progress.clamp(0, 1).toDouble(),
    );
  }
}

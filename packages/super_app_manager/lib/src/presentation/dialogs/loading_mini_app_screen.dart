import 'package:flutter/material.dart';
import 'package:super_app_manager/src/l10n/super_app_manager_strings.dart';
import 'package:super_app_manager/src/mini_app_entity/mini_app_entity.dart';

import '../host_chrome.dart';

class LoadingMiniAppScreen extends StatelessWidget {
  const LoadingMiniAppScreen({super.key, required this.miniApp});

  final MiniAppEntity miniApp;

  @override
  Widget build(BuildContext context) {
    return HostStatusPage(
      miniApp: miniApp,
      title: miniApp.name,
      message: context.samStrings.loading,
      progress: true,
    );
  }
}

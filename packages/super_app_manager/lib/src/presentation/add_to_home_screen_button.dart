import 'package:material_ui/material_ui.dart';
import 'package:super_app_manager/src/l10n/super_app_manager_strings.dart';
import 'package:super_app_manager/src/mini_app_entity/mini_app_entity.dart';
import 'package:super_app_manager/src/shortcuts/super_app_shortcuts.dart';

import 'host_chrome.dart';

/// Info-sheet control that asks the host to pin [miniApp] to the Home Screen.
class AddToHomeScreenButton extends StatelessWidget {
  const AddToHomeScreenButton({
    super.key,
    required this.miniApp,
    @Deprecated('Unused. Kept so existing call sites compile.') this.foreground,
    @Deprecated('Unused. Kept so existing call sites compile.')
    this.borderColor,
  });

  final MiniAppEntity miniApp;
  final Color? foreground;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return HostActionRow(
      tone: HostTone.fromApp(context, miniApp),
      icon: Icons.add_to_home_screen_outlined,
      label: context.samStrings.addToHomeScreen,
      onTap: () => SuperAppShortcuts.pinFromUi(context, miniApp),
    );
  }
}

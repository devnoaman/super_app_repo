import 'package:material_ui/material_ui.dart';

import '../l10n/super_app_manager_strings.dart';
import '../mini_app_entity/mini_app_entity.dart';
import 'add_to_home_screen_button.dart';
import 'host_chrome.dart';
import 'mini_app_permission_access.dart';

/// About-this-mini-app sheet. [leading] is host chrome such as theme controls.
class MiniAppInfoSheet extends StatelessWidget {
  const MiniAppInfoSheet({
    super.key,
    required this.miniApp,
    this.userId = '',
    this.onReload,
    this.leading,
  });

  final MiniAppEntity miniApp;

  /// Signed-in user. When set, each consent permission can be allowed again.
  final String userId;
  final VoidCallback? onReload;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = context.samStrings;
    final description = miniApp.description?.trim();
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    final tone = HostTone.fromApp(context, miniApp);

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: MiniAppMark(miniApp: miniApp, size: 64)),
              const SizedBox(height: 12),
              Text(
                miniApp.name,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${strings.version} ${miniApp.version}',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: muted),
              ),
              if (miniApp.offline != null) ...[
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.cloud_off_outlined,
                      size: 16,
                      color: ShellColor.confirm,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      strings.worksOffline,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: ShellColor.confirm,
                      ),
                    ),
                  ],
                ),
              ],
              if (leading != null) ...[
                const SizedBox(height: 20),
                leading!,
              ],
              if (description != null && description.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, height: 1.4, color: muted),
                ),
              ],
              if (miniApp.requiredPermissions.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text(
                  strings.thisAppCan,
                  style: TextStyle(fontSize: 13, color: muted),
                ),
                const SizedBox(height: 8),
                MiniAppPermissionAccess(
                  miniApp: miniApp,
                  userId: userId,
                  tone: tone,
                  onChanged: onReload == null
                      ? null
                      : () {
                          Navigator.of(context).pop();
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            onReload!();
                          });
                        },
                ),
              ],
              const SizedBox(height: 8),
              AddToHomeScreenButton(miniApp: miniApp),
              if (onReload != null)
                HostActionRow(
                  tone: tone,
                  icon: Icons.refresh_rounded,
                  label: strings.reload,
                  onTap: () {
                    Navigator.of(context).pop();
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      onReload!();
                    });
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

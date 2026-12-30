import 'package:material_ui/material_ui.dart';

import '../l10n/super_app_manager_strings.dart';
import '../mini_app_entity/mini_app_entity.dart';

/// Platform chrome for mini-app prompts.
///
/// Follows Super App permission UI (Alipay bottom sheet, WeChat/iOS split
/// text actions): mini-app color is identity only, never a filled button.
abstract final class ShellColor {
  /// System confirm action (iOS / WeChat modal), not Material `primary`.
  static const confirm = Color(0xFF007AFF);
  static const hairline = Color(0x293C3C43);
  static const handle = Color(0xFFD1D1D6);
  static const group = Color(0xFFF2F2F7);
}

/// Kept so existing call sites compile. Accent tints the mini-app mark only.
class HostTone {
  const HostTone({
    required this.accent,
    required this.ink,
    required this.onInk,
    required this.wash,
    required this.well,
    required this.hairline,
  });

  static const hostInk = Color(0xFF1C1C1E);

  final Color accent;
  final Color ink;
  final Color onInk;
  final Color wash;
  final Color well;
  final Color hairline;

  factory HostTone.of(BuildContext context, Color accent) {
    return HostTone(
      accent: accent,
      ink: hostInk,
      onInk: Colors.white,
      wash: Colors.transparent,
      well: ShellColor.group,
      hairline: ShellColor.hairline,
    );
  }

  factory HostTone.fromApp(BuildContext context, MiniAppEntity app) =>
      HostTone.of(context, app.primaryColor);

  factory HostTone.host(BuildContext context) => HostTone.of(context, hostInk);
}

class MiniAppMark extends StatelessWidget {
  const MiniAppMark({
    super.key,
    required this.miniApp,
    this.size = 40,
    this.busy = false,
  });

  final MiniAppEntity miniApp;
  final double size;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final initial = miniApp.name.trim().isEmpty
        ? '?'
        : String.fromCharCodes(miniApp.name.runes.take(1));
    final url = miniApp.logoUrl;
    final mark = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: ShellColor.group,
        border: Border.all(
          color: miniApp.primaryColor.withValues(alpha: 0.45),
          width: 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: url == null || url.isEmpty
          ? Center(
              child: Text(
                initial.toUpperCase(),
                style: TextStyle(
                  color: HostTone.hostInk,
                  fontWeight: FontWeight.w600,
                  fontSize: size * 0.36,
                ),
              ),
            )
          : Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Center(
                child: Text(
                  initial.toUpperCase(),
                  style: TextStyle(
                    color: HostTone.hostInk,
                    fontWeight: FontWeight.w600,
                    fontSize: size * 0.36,
                  ),
                ),
              ),
            ),
    );
    if (!busy) return mark;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          mark,
          SizedBox.square(
            dimension: size * 0.42,
            child: const CircularProgressIndicator(
              strokeWidth: 2,
              color: ShellColor.confirm,
            ),
          ),
        ],
      ),
    );
  }
}

class HostIdentity extends StatelessWidget {
  const HostIdentity({
    super.key,
    required this.miniApp,
    this.markSize = 40,
    this.busy = false,
  });

  final MiniAppEntity miniApp;
  final double markSize;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.45);
    return Row(
      children: [
        MiniAppMark(miniApp: miniApp, size: markSize, busy: busy),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                miniApp.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'v${miniApp.version}',
                style: TextStyle(fontSize: 12, color: muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum HostButtonKind { ink, ghost, text }

class HostButton extends StatelessWidget {
  const HostButton.ink({
    super.key,
    required this.tone,
    required this.label,
    required this.onPressed,
    this.loading = false,
  }) : kind = HostButtonKind.ink;

  const HostButton.ghost({
    super.key,
    required this.tone,
    required this.label,
    required this.onPressed,
    this.loading = false,
  }) : kind = HostButtonKind.ghost;

  const HostButton.text({
    super.key,
    required this.tone,
    required this.label,
    required this.onPressed,
    this.loading = false,
  }) : kind = HostButtonKind.text;

  final HostTone tone;
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final HostButtonKind kind;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final emphasized = kind == HostButtonKind.ink;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onPressed : null,
      // The words below would be read out a second time.
      excludeSemantics: true,
      child: GestureDetector(
        onTap: enabled ? onPressed : null,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: 52,
          child: Center(
            child: loading
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ShellColor.confirm,
                    ),
                  )
                : Text(
                    label,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: emphasized
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: emphasized
                          ? ShellColor.confirm
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Alipay / WeChat / iOS: Don't Allow | Allow on one row, hairline split.
class ShellSplitBar extends StatelessWidget {
  const ShellSplitBar({
    super.key,
    required this.dismissLabel,
    required this.confirmLabel,
    required this.onDismiss,
    required this.onConfirm,
    this.confirmLoading = false,
  });

  final String dismissLabel;
  final String confirmLabel;
  final VoidCallback? onDismiss;
  final VoidCallback? onConfirm;
  final bool confirmLoading;

  @override
  Widget build(BuildContext context) {
    final tone = HostTone.host(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const ColoredBox(
          color: ShellColor.hairline,
          child: SizedBox(height: 1),
        ),
        SizedBox(
          height: 52,
          child: Row(
            children: [
              Expanded(
                child: HostButton.text(
                  tone: tone,
                  label: dismissLabel,
                  onPressed: onDismiss,
                ),
              ),
              const ColoredBox(
                color: ShellColor.hairline,
                child: SizedBox(width: 1, height: double.infinity),
              ),
              Expanded(
                child: HostButton.ink(
                  tone: tone,
                  label: confirmLabel,
                  onPressed: onConfirm,
                  loading: confirmLoading,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class HostStatusAction {
  const HostStatusAction.filled({
    required this.label,
    required this.onPressed,
    this.loading = false,
  }) : kind = HostButtonKind.ink;

  const HostStatusAction.outlined({
    required this.label,
    required this.onPressed,
    this.loading = false,
  }) : kind = HostButtonKind.ghost;

  const HostStatusAction.text({
    required this.label,
    required this.onPressed,
    this.loading = false,
  }) : kind = HostButtonKind.text;

  final String label;
  final VoidCallback onPressed;
  final bool loading;
  final HostButtonKind kind;
}

class HostStatusPage extends StatelessWidget {
  const HostStatusPage({
    super.key,
    required this.miniApp,
    required this.title,
    required this.message,
    this.detail,
    this.progress = false,
    this.fraction,
    this.actions = const [],
  });

  final MiniAppEntity miniApp;
  final String title;
  final String message;
  final String? detail;
  final bool progress;

  /// Determinate load, from 0 to 1. Shown as a bar instead of a spinner.
  final double? fraction;
  final List<HostStatusAction> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    final tone = HostTone.fromApp(context, miniApp);

    return Material(
      color: theme.colorScheme.surface,
      child: SizedBox.expand(
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MiniAppMark(
                          miniApp: miniApp,
                          size: 64,
                          busy: progress && fraction == null,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.4,
                            color: muted,
                          ),
                        ),
                        if (fraction != null) ...[
                          const SizedBox(height: 20),
                          Semantics(
                            label: context.samStrings.loadingProgress,
                            value: '${(fraction!.clamp(0, 1) * 100).round()}%',
                            child: SizedBox(
                              width: 220,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  value: fraction!.clamp(0, 1).toDouble(),
                                  minHeight: 4,
                                  backgroundColor: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.08),
                                  color: ShellColor.confirm,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${(fraction!.clamp(0, 1) * 100).round()}%',
                            style: TextStyle(fontSize: 13, color: muted),
                          ),
                        ],
                        if (detail != null && detail!.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            detail!,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (actions.isNotEmpty)
                Column(
                  children: [
                    const ColoredBox(
                      color: ShellColor.hairline,
                      child: SizedBox(height: 1),
                    ),
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0)
                        const ColoredBox(
                          color: ShellColor.hairline,
                          child: SizedBox(height: 1),
                        ),
                      HostButton.ink(
                        tone: tone,
                        label: actions[i].label,
                        onPressed: actions[i].onPressed,
                        loading: actions[i].loading,
                      )._asKind(actions[i].kind),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

extension on HostButton {
  Widget _asKind(HostButtonKind kind) {
    return switch (kind) {
      HostButtonKind.ink => HostButton.ink(
        tone: tone,
        label: label,
        onPressed: onPressed,
        loading: loading,
      ),
      HostButtonKind.ghost => HostButton.ghost(
        tone: tone,
        label: label,
        onPressed: onPressed,
        loading: loading,
      ),
      HostButtonKind.text => HostButton.text(
        tone: tone,
        label: label,
        onPressed: onPressed,
        loading: loading,
      ),
    };
  }
}

class HostSheet extends StatelessWidget {
  const HostSheet({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          const Center(
            child: SizedBox(
              width: 36,
              height: 4,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: ShellColor.handle,
                  borderRadius: BorderRadius.all(Radius.circular(2)),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

Future<T?> showHostSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.4),
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: HostSheet(child: builder(context)),
    ),
  );
}

class HostDialogCard extends StatelessWidget {
  const HostDialogCard({super.key, required this.child, this.footer});

  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 52),
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          elevation: 0,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                  child: child,
                ),
                if (footer != null) footer!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<T?> showHostDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (context, _, _) => builder(context),
    transitionBuilder: (context, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class HostActionRow extends StatelessWidget {
  const HostActionRow({
    super.key,
    required this.tone,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final HostTone tone;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.45);
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 22, color: muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 16, height: 1.25),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}

class HostField extends StatelessWidget {
  const HostField({
    super.key,
    required this.tone,
    required this.controller,
    required this.label,
    this.enabled = true,
    this.errorText,
    this.onSubmitted,
  });

  final HostTone tone;
  final TextEditingController controller;
  final String label;
  final bool enabled;
  final String? errorText;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(10);
    return TextField(
      controller: controller,
      enabled: enabled,
      textInputAction: TextInputAction.done,
      onSubmitted: onSubmitted,
      cursorColor: ShellColor.confirm,
      style: const TextStyle(fontSize: 16),
      decoration: InputDecoration(
        labelText: label,
        errorText: errorText,
        filled: true,
        fillColor: ShellColor.group,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: ShellColor.confirm, width: 1),
        ),
      ),
    );
  }
}

IconData permissionIcon(String permission) {
  return switch (permission.toLowerCase()) {
    'camera' => Icons.photo_camera_outlined,
    'scan' => Icons.qr_code_scanner,
    'location' => Icons.place_outlined,
    'filesave' => Icons.folder_outlined,
    'share' => Icons.ios_share,
    'uri' => Icons.open_in_new,
    'drafts' => Icons.notes_outlined,
    'outbox' => Icons.outbox_outlined,
    'auth' => Icons.person_outline,
    'alarm' => Icons.alarm_outlined,
    'payment' => Icons.payments_outlined,
    'microphone' || 'mic' || 'audio' => Icons.mic_none,
    _ => Icons.apps_outlined,
  };
}

class PermissionList extends StatelessWidget {
  const PermissionList({
    super.key,
    required this.permissions,
    this.tone,
    this.trailing,
  });

  final Iterable<String> permissions;
  final HostTone? tone;

  /// A control for one permission, such as the allow switch. Null keeps the
  /// row as a description only.
  final Widget? Function(String permission)? trailing;

  @override
  Widget build(BuildContext context) {
    final strings = context.samStrings;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.45);

    return Column(
      children: [
        for (final permission in permissions)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(permissionIcon(permission), size: 22, color: muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.permissionLabel(permission),
                        style: const TextStyle(fontSize: 16, height: 1.25),
                      ),
                      if (strings.permissionDetail(permission).isNotEmpty)
                        Text(
                          strings.permissionDetail(permission),
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            color: muted,
                          ),
                        ),
                    ],
                  ),
                ),
                ?trailing?.call(permission),
              ],
            ),
          ),
      ],
    );
  }
}

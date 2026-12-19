import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:super_app_manager/super_app_manager.dart';

/// Dummy Super App chrome for every sheet and dialog `super_app_manager`
/// asks the host to present. Wired once through [SuperAppManagerUiScope].
abstract final class SuperAppShellUi {
  static const manager = SuperAppManagerUi(
    externalLink: confirmExternalLink,
    authConsent: confirmAuthConsent,
    permissionConsent: confirmPermissionConsent,
    saveFile: promptSaveFile,
  );

  static Future<bool> confirmExternalLink(
    BuildContext context,
    MiniAppEntity miniApp,
    Uri uri,
  ) async {
    final allowed = await showSuperAppDialog<bool>(
      context: context,
      builder: (_) => _ExternalLinkBody(miniApp: miniApp, uri: uri),
    );
    return allowed ?? false;
  }

  static Future<bool> confirmAuthConsent(
    BuildContext context,
    AuthConsentDetails details,
  ) async {
    final allowed = await showSuperAppSheet<bool>(
      context: context,
      accent: details.miniApp.primaryColor,
      builder: (_) => _AuthConsentBody(details: details),
    );
    return allowed ?? false;
  }

  static Future<bool> confirmPermissionConsent(
    BuildContext context,
    PermissionConsentDetails details,
  ) async {
    final allowed = await showSuperAppSheet<bool>(
      context: context,
      accent: details.miniApp.primaryColor,
      builder: (_) => _PermissionConsentBody(details: details),
    );
    return allowed ?? false;
  }

  static Future<bool> promptSaveFile(
    BuildContext context,
    SaveFileDetails details,
  ) async {
    final saved = await showSuperAppSheet<bool>(
      context: context,
      accent: details.miniApp?.primaryColor,
      builder: (_) => _SaveFileBody(details: details),
    );
    return saved ?? false;
  }

  static Future<void> showInfo(
    BuildContext context,
    MiniAppInfoDetails info, {
    Widget? leading,
  }) {
    return showSuperAppSheet<void>(
      context: context,
      accent: info.miniApp.primaryColor,
      builder: (_) => MiniAppInfoSheet(
        miniApp: info.miniApp,
        userId: info.userId,
        onReload: info.reload,
        leading: leading,
      ),
    );
  }
}

// ─── Chrome ──────────────────────────────────────────────────────────────────

Color _inkOn(Color accent) =>
    accent.computeLuminance() < 0.4 ? Colors.white : Colors.black87;

Color _mutedOf(BuildContext context) =>
    Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.58);

Future<T?> showSuperAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? accent,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.48),
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SuperAppSheet(accent: accent, child: builder(context)),
    ),
  );
}

Future<T?> showSuperAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.5),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (context, _, _) => builder(context),
    transitionBuilder: (context, anim, _, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class SuperAppSheet extends StatelessWidget {
  const SuperAppSheet({super.key, required this.child, this.accent});

  final Widget child;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: surface.withValues(alpha: 0.94),
            border: Border(
              top: BorderSide(
                color: (accent ?? Theme.of(context).colorScheme.outline)
                    .withValues(alpha: 0.55),
                width: 3,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class SuperAppDialogCard extends StatelessWidget {
  const SuperAppDialogCard({super.key, required this.child, this.accent});

  final Widget child;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: surface.withValues(alpha: 0.96),
                  border: Border.all(
                    color: (accent ?? Theme.of(context).colorScheme.outline)
                        .withValues(alpha: 0.35),
                  ),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SuperAppActions extends StatelessWidget {
  const SuperAppActions({
    super.key,
    required this.confirmLabel,
    required this.onConfirm,
    this.dismissLabel,
    this.onDismiss,
    this.accent,
    this.busy = false,
  });

  final String confirmLabel;
  final VoidCallback? onConfirm;
  final String? dismissLabel;
  final VoidCallback? onDismiss;
  final Color? accent;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final color = accent ?? Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: busy ? null : onConfirm,
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: _inkOn(color),
                disabledBackgroundColor: color.withValues(alpha: 0.4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: busy
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _inkOn(color),
                      ),
                    )
                  : Text(confirmLabel),
            ),
          ),
          if (dismissLabel != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: TextButton(
                onPressed: busy ? null : onDismiss,
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.onSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Text(dismissLabel!),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AppMark extends StatelessWidget {
  const _AppMark({required this.miniApp, this.size = 52});

  final MiniAppEntity miniApp;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = miniApp.logoUrl;
    final initial = miniApp.name.trim().isEmpty
        ? '?'
        : String.fromCharCodes(miniApp.name.runes.take(1)).toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: miniApp.primaryColor.withValues(alpha: 0.16),
        border: Border.all(
          color: miniApp.primaryColor.withValues(alpha: 0.55),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: miniApp.primaryColor.withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: url == null || url.isEmpty
          ? Center(
              child: Text(
                initial,
                style: TextStyle(
                  color: miniApp.primaryColor,
                  fontWeight: FontWeight.w700,
                  fontSize: size * 0.36,
                ),
              ),
            )
          : Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Center(
                child: Text(
                  initial,
                  style: TextStyle(
                    color: miniApp.primaryColor,
                    fontWeight: FontWeight.w700,
                    fontSize: size * 0.36,
                  ),
                ),
              ),
            ),
    );
  }
}

// ─── Bodies ──────────────────────────────────────────────────────────────────

class _ExternalLinkBody extends StatelessWidget {
  const _ExternalLinkBody({required this.miniApp, required this.uri});

  final MiniAppEntity miniApp;
  final Uri uri;

  @override
  Widget build(BuildContext context) {
    final strings = SuperAppManagerStrings.of(context);
    final muted = _mutedOf(context);
    final host = uri.host.isNotEmpty ? uri.host : uri.toString();

    return SuperAppDialogCard(
      accent: miniApp.primaryColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 8),
            child: Column(
              children: [
                _AppMark(miniApp: miniApp),
                const SizedBox(height: 16),
                Text(
                  strings.externalLinkTitle(miniApp.name),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  strings.externalLinkMessage,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, height: 1.45, color: muted),
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: miniApp.primaryColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    host,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: miniApp.primaryColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SuperAppActions(
            accent: miniApp.primaryColor,
            confirmLabel: strings.open,
            dismissLabel: strings.cancel,
            onConfirm: () => Navigator.of(context).pop(true),
            onDismiss: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}

class _AuthConsentBody extends StatelessWidget {
  const _AuthConsentBody({required this.details});

  final AuthConsentDetails details;

  @override
  Widget build(BuildContext context) {
    final strings = SuperAppManagerStrings.of(context);
    final muted = _mutedOf(context);
    final miniApp = details.miniApp;
    final items = [
      (Icons.badge_outlined, strings.authScopeIdentity),
      for (final scope in details.scopes)
        (_iconForScope(scope), strings.authScopeLabel(scope)),
    ];

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _AppMark(miniApp: miniApp, size: 48),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        strings.authConsentTitle(miniApp.name),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  strings.authConsentMessage,
                  style: TextStyle(fontSize: 15, height: 1.45, color: muted),
                ),
                const SizedBox(height: 16),
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: miniApp.primaryColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(item.$1, color: miniApp.primaryColor),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            item.$2,
                            style: const TextStyle(
                              fontSize: 16,
                              height: 1.3,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          SuperAppActions(
            accent: miniApp.primaryColor,
            confirmLabel: strings.allow,
            dismissLabel: strings.dontAllow,
            onConfirm: () => Navigator.of(context).pop(true),
            onDismiss: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}

class _PermissionConsentBody extends StatelessWidget {
  const _PermissionConsentBody({required this.details});

  final PermissionConsentDetails details;

  @override
  Widget build(BuildContext context) {
    final strings = SuperAppManagerStrings.of(context);
    final muted = _mutedOf(context);
    final miniApp = details.miniApp;
    final permission = details.permission;
    final detail = strings.permissionDetail(permission);

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _AppMark(miniApp: miniApp, size: 48),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        strings.permissionConsentTitle(miniApp.name),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  strings.permissionConsentMessage,
                  style: TextStyle(fontSize: 15, height: 1.45, color: muted),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: miniApp.primaryColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        _iconForPermission(permission),
                        color: miniApp.primaryColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strings.permissionLabel(permission),
                            style: const TextStyle(
                              fontSize: 16,
                              height: 1.3,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (detail.isNotEmpty)
                            Text(
                              detail,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.35,
                                color: muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SuperAppActions(
            accent: miniApp.primaryColor,
            confirmLabel: strings.allow,
            dismissLabel: strings.dontAllow,
            onConfirm: () => Navigator.of(context).pop(true),
            onDismiss: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}

class _SaveFileBody extends StatefulWidget {
  const _SaveFileBody({required this.details});

  final SaveFileDetails details;

  @override
  State<_SaveFileBody> createState() => _SaveFileBodyState();
}

class _SaveFileBodyState extends State<_SaveFileBody> {
  late final TextEditingController _name;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.details.suggestedFileName);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _sizeLabel {
    final bytes = widget.details.bytes.length;
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.details.save(_name.text.trim());
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = SuperAppManagerStrings.of(context).saveFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = SuperAppManagerStrings.of(context);
    final muted = _mutedOf(context);
    final accent =
        widget.details.miniApp?.primaryColor ??
        Theme.of(context).colorScheme.primary;

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  strings.saveFile,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${strings.saveFileSubtitle} · $_sizeLabel',
                  style: TextStyle(fontSize: 14, height: 1.4, color: muted),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _name,
                  enabled: !_saving,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    labelText: strings.fileName,
                    errorText: _error,
                    filled: true,
                    fillColor: accent.withValues(alpha: 0.08),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: accent, width: 1.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SuperAppActions(
            accent: accent,
            busy: _saving,
            confirmLabel: strings.saveFile,
            dismissLabel: strings.cancel,
            onConfirm: _save,
            onDismiss: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}

IconData _iconForPermission(String permission) {
  switch (permission) {
    case 'camera':
      return Icons.photo_camera_outlined;
    case 'scan':
      return Icons.qr_code_scanner;
    case 'location':
      return Icons.place_outlined;
    case 'fileSave':
      return Icons.folder_outlined;
    case 'share':
      return Icons.ios_share;
    case 'uri':
      return Icons.open_in_new;
    case 'alarm':
      return Icons.alarm_outlined;
    case 'microphone':
      return Icons.mic_none;
    default:
      return Icons.check_circle_outline;
  }
}

IconData _iconForScope(String scope) {
  switch (scope.toLowerCase()) {
    case 'profile':
    case 'user':
      return Icons.person_outline;
    case 'phone':
      return Icons.phone_outlined;
    case 'email':
      return Icons.mail_outline;
    default:
      return Icons.check_circle_outline;
  }
}

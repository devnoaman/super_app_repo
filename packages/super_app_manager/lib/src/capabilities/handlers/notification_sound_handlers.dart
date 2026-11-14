import 'package:super_app_common/super_app_common.dart';

import '../../sounds/super_app_sounds.dart';
import '../capability_handler.dart';
import '../shell_context.dart';

/// The calling mini app's notification sound switch, and the host's.
class GetNotificationSoundHandler extends CapabilityHandler<void, NotificationSound> {
  const GetNotificationSoundHandler();

  @override
  ShellCapability<void, NotificationSound> get capability => Capabilities.getNotificationSound;

  @override
  Future<NotificationSound?> handle(ShellContext ctx, void request) async {
    await SuperAppSounds.load();
    return SuperAppSounds.stateFor(_caller(ctx));
  }
}

/// Turns the calling mini app's notification sounds on or off. The caller is
/// the host-verified mini app, so a mini app can only change its own.
class SetNotificationSoundHandler extends CapabilityHandler<bool, NotificationSound> {
  const SetNotificationSoundHandler();

  @override
  ShellCapability<bool, NotificationSound> get capability => Capabilities.setNotificationSound;

  @override
  Future<NotificationSound?> handle(ShellContext ctx, bool enabled) async {
    final miniAppId = _caller(ctx);
    await SuperAppSounds.setEnabledFor(miniAppId, enabled);
    return SuperAppSounds.stateFor(miniAppId);
  }
}

String _caller(ShellContext ctx) {
  final id = ctx.miniApp?.id;
  if (id == null || id.isEmpty) {
    throw const ShellException(
      ShellErrorCode.notSupported,
      'Notification sounds need a host-launched mini app.',
    );
  }
  return id;
}

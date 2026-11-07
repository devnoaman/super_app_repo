import 'package:super_app_common/super_app_common.dart';

import '../../alarms/super_app_alarms.dart';
import '../capability_handler.dart';
import '../shell_context.dart';

String _userId(ShellContext ctx) => ctx.config?.userId ?? '';
String _miniAppId(ShellContext ctx) => ctx.miniApp?.id ?? 'standalone';

class ScheduleAlarmHandler
    extends CapabilityHandler<ScheduleAlarmRequest, ScheduledAlarm> {
  @override
  ShellCapability<ScheduleAlarmRequest, ScheduledAlarm> get capability =>
      Capabilities.scheduleAlarm;

  @override
  Future<ScheduledAlarm> handle(
    ShellContext ctx,
    ScheduleAlarmRequest request,
  ) => SuperAppAlarms.schedule(
    userId: _userId(ctx),
    miniAppId: _miniAppId(ctx),
    request: request,
  );
}

class CancelAlarmHandler extends CapabilityHandler<String, bool> {
  @override
  ShellCapability<String, bool> get capability => Capabilities.cancelAlarm;

  @override
  Future<bool> handle(ShellContext ctx, String id) => SuperAppAlarms.cancel(
    userId: _userId(ctx),
    miniAppId: _miniAppId(ctx),
    id: id,
  );
}

class ListAlarmsHandler extends CapabilityHandler<void, List<ScheduledAlarm>> {
  @override
  ShellCapability<void, List<ScheduledAlarm>> get capability =>
      Capabilities.listAlarms;

  @override
  Future<List<ScheduledAlarm>> handle(ShellContext ctx, void request) =>
      SuperAppAlarms.list(userId: _userId(ctx), miniAppId: _miniAppId(ctx));
}

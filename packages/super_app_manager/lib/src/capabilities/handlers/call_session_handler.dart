import 'package:super_app_common/super_app_common.dart';

import '../../media/super_app_call_session.dart';
import '../../media/super_app_calls.dart';
import '../capability_handler.dart';
import '../shell_context.dart';

class SetCallActiveHandler extends CapabilityHandler<bool, void> {
  const SetCallActiveHandler();

  @override
  ShellCapability<bool, void> get capability => Capabilities.setCallActive;

  @override
  Future<void> handle(ShellContext ctx, bool active) async {
    final id = ctx.miniApp?.id;
    if (id == null) return;
    SuperAppCallSession.setActive(id, active);
    if (active) {
      final call = SuperAppCalls.activeFor(id);
      if (call != null) {
        await SuperAppCalls.updateCall(
          CallUpdate(callId: call.callId, connected: true),
        );
      }
    } else {
      await SuperAppCalls.endAll(miniAppId: id);
    }
  }
}

class ReportIncomingCallHandler
    extends CapabilityHandler<IncomingCallRequest, void> {
  const ReportIncomingCallHandler();

  @override
  ShellCapability<IncomingCallRequest, void> get capability =>
      Capabilities.reportIncomingCall;

  @override
  Future<void> handle(ShellContext ctx, IncomingCallRequest request) async {
    final id = _miniAppId(ctx);
    _requireCallId(request.callId);
    await SuperAppCalls.reportIncoming(request.toCall(id));
  }
}

class ReportOutgoingCallHandler
    extends CapabilityHandler<IncomingCallRequest, void> {
  const ReportOutgoingCallHandler();

  @override
  ShellCapability<IncomingCallRequest, void> get capability =>
      Capabilities.reportOutgoingCall;

  @override
  Future<void> handle(ShellContext ctx, IncomingCallRequest request) async {
    final id = _miniAppId(ctx);
    _requireCallId(request.callId);
    await SuperAppCalls.reportOutgoing(request.toCall(id));
  }
}

class EndCallHandler extends CapabilityHandler<String, void> {
  const EndCallHandler();

  @override
  ShellCapability<String, void> get capability => Capabilities.endCall;

  @override
  Future<void> handle(ShellContext ctx, String callId) async {
    _requireCallId(callId);
    final existing = SuperAppCalls.byId(callId);
    if (existing != null && existing.miniAppId != _miniAppId(ctx)) {
      throw const ShellException(
        ShellErrorCode.failed,
        'That call does not belong to this mini app',
      );
    }
    await SuperAppCalls.endCall(callId);
  }
}

class UpdateCallHandler extends CapabilityHandler<CallUpdate, void> {
  const UpdateCallHandler();

  @override
  ShellCapability<CallUpdate, void> get capability => Capabilities.updateCall;

  @override
  Future<void> handle(ShellContext ctx, CallUpdate update) async {
    _requireCallId(update.callId);
    final existing = SuperAppCalls.byId(update.callId);
    if (existing != null && existing.miniAppId != _miniAppId(ctx)) {
      throw const ShellException(
        ShellErrorCode.failed,
        'That call does not belong to this mini app',
      );
    }
    await SuperAppCalls.updateCall(update);
  }
}

class TakePendingCallHandler extends CapabilityHandler<void, CallInfo?> {
  const TakePendingCallHandler();

  @override
  ShellCapability<void, CallInfo?> get capability =>
      Capabilities.takePendingCall;

  @override
  Future<CallInfo?> handle(ShellContext ctx, void request) async =>
      SuperAppCalls.pendingFor(_miniAppId(ctx));
}

String _miniAppId(ShellContext ctx) => ctx.miniApp?.id ?? 'standalone';

void _requireCallId(String callId) {
  if (callId.isEmpty || callId.length > 128) {
    throw const ShellException(
      ShellErrorCode.failed,
      'callId must be 1-128 characters',
    );
  }
}

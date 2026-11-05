import 'package:super_app_common/super_app_common.dart';

import 'shell_context.dart';

/// Implements one [ShellCapability] on the shell side.
///
/// Return `null` from [handle] when the user cancelled; it reaches the mini
/// app as a `cancelled` [ShellException] for capabilities with a result.
/// Throw [ShellException] for any other expected failure.
abstract class CapabilityHandler<Req, Res> {
  const CapabilityHandler();

  ShellCapability<Req, Res> get capability;

  Future<Res?> handle(ShellContext ctx, Req request);

  /// Decodes [payload], runs [handle] and encodes the result.
  Future<Object?> handleJson(ShellContext ctx, Object? payload) async {
    final request = capability.decodeRequest(payload);
    final result = await handle(ctx, request);
    if (result == null) {
      if (capability.nullResultIsCancel) {
        throw const ShellException(ShellErrorCode.cancelled);
      }
      return null;
    }
    return capability.encodeResult(result);
  }
}

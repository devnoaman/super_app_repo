import 'package:super_app_common/super_app_common.dart';

import '../../outbox/super_app_outbox.dart';
import '../capability_handler.dart';
import '../shell_context.dart';

/// Like drafts, scoped by the host's user and verified mini app, never by
/// anything in the request.
String _userId(ShellContext ctx) => ctx.config?.userId ?? '';
String _miniAppId(ShellContext ctx) => ctx.miniApp?.id ?? 'standalone';

class EnqueueRequestHandler
    extends CapabilityHandler<OutboxRequest, OutboxItem> {
  @override
  ShellCapability<OutboxRequest, OutboxItem> get capability =>
      Capabilities.enqueueRequest;

  @override
  Future<OutboxItem> handle(ShellContext ctx, OutboxRequest request) =>
      SuperAppOutbox.enqueue(
        userId: _userId(ctx),
        miniAppId: _miniAppId(ctx),
        miniApp: ctx.miniApp,
        request: request,
      );
}

class ListOutboxHandler extends CapabilityHandler<String?, List<OutboxItem>> {
  @override
  ShellCapability<String?, List<OutboxItem>> get capability =>
      Capabilities.listOutbox;

  @override
  Future<List<OutboxItem>> handle(ShellContext ctx, String? service) async => [
    for (final entry in await SuperAppOutbox.storage.list(
      userId: _userId(ctx),
      miniAppId: _miniAppId(ctx),
      service: service,
    ))
      entry.item.update(
        status: entry.item.status,
        updatedAt: entry.item.updatedAt,
        attempts: entry.item.attempts,
        nextAttemptAt: entry.item.nextAttemptAt,
        lastError: entry.item.lastError,
        responseStatus: entry.item.responseStatus,
        responseBody: entry.item.responseBody,
        body: entry.body,
      ),
  ];
}

class RemoveOutboxItemHandler extends CapabilityHandler<String, bool> {
  @override
  ShellCapability<String, bool> get capability => Capabilities.removeOutboxItem;

  @override
  Future<bool> handle(ShellContext ctx, String id) =>
      SuperAppOutbox.storage.delete(_userId(ctx), _miniAppId(ctx), id);
}

class FlushOutboxHandler extends CapabilityHandler<String?, int> {
  @override
  ShellCapability<String?, int> get capability => Capabilities.flushOutbox;

  @override
  Future<int> handle(ShellContext ctx, String? service) async {
    await SuperAppOutbox.flush(force: true);
    final pending = await SuperAppOutbox.storage.list(
      userId: _userId(ctx),
      miniAppId: _miniAppId(ctx),
      service: service,
      status: OutboxStatus.pending,
    );
    return pending.length;
  }
}

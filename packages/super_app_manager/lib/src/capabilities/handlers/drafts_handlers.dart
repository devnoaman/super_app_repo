import 'dart:convert';

import 'package:super_app_common/super_app_common.dart';

import '../../drafts/draft_storage.dart';
import '../../drafts/super_app_drafts.dart';
import '../capability_handler.dart';
import '../shell_context.dart';

/// Shared by the drafts handlers: resolves who is asking and validates input.
mixin _Drafts {
  DraftStorage get storage => SuperAppDrafts.storage;
  DraftLimits get limits => SuperAppDrafts.limits;

  /// From the host's verified mini app and signed-in user, never from the
  /// request, so mini apps can't read each other's or another user's drafts.
  DraftScope scopeOf(ShellContext ctx) => DraftScope(
    userId: ctx.config?.userId ?? '',
    miniAppId: ctx.miniApp?.id ?? 'standalone',
  );

  String key(String value, String name) {
    if (value.isEmpty || value.length > limits.maxKeyLength) {
      throw ShellException(
        ShellErrorCode.failed,
        'Draft $name must be 1-${limits.maxKeyLength} characters',
      );
    }
    return value;
  }
}

class SaveDraftHandler extends CapabilityHandler<SaveDraftRequest, DraftInfo>
    with _Drafts {
  @override
  ShellCapability<SaveDraftRequest, DraftInfo> get capability =>
      Capabilities.saveDraft;

  @override
  Future<DraftInfo> handle(ShellContext ctx, SaveDraftRequest request) async {
    final scope = scopeOf(ctx);
    final service = key(request.service, 'service');
    final id = key(request.id, 'id');

    final size = utf8.encode(jsonEncode(request.data)).length;
    if (size > limits.maxDraftBytes) {
      throw ShellException(
        ShellErrorCode.failed,
        'Draft is $size bytes; the limit is ${limits.maxDraftBytes}',
      );
    }
    final exists = await storage.get(scope, service, id) != null;
    if (!exists && await storage.count(scope) >= limits.maxDraftsPerMiniApp) {
      throw ShellException(
        ShellErrorCode.failed,
        'Draft limit reached (${limits.maxDraftsPerMiniApp}); delete old '
        'drafts first',
      );
    }

    final now = DateTime.now();
    final draft = Draft(
      service: service,
      id: id,
      title: request.title,
      schemaVersion: request.schemaVersion,
      data: request.data,
      updatedAt: now,
      expiresAt: request.ttl == null ? null : now.add(request.ttl!),
    );
    await storage.put(scope, draft);
    return DraftInfo(
      service: draft.service,
      id: draft.id,
      title: draft.title,
      schemaVersion: draft.schemaVersion,
      updatedAt: draft.updatedAt,
      expiresAt: draft.expiresAt,
    );
  }
}

class GetDraftHandler extends CapabilityHandler<DraftRef, Draft?> with _Drafts {
  @override
  ShellCapability<DraftRef, Draft?> get capability => Capabilities.getDraft;

  @override
  Future<Draft?> handle(ShellContext ctx, DraftRef request) => storage.get(
    scopeOf(ctx),
    key(request.service, 'service'),
    key(request.id, 'id'),
  );
}

class ListDraftsHandler extends CapabilityHandler<String?, List<DraftInfo>>
    with _Drafts {
  @override
  ShellCapability<String?, List<DraftInfo>> get capability =>
      Capabilities.listDrafts;

  @override
  Future<List<DraftInfo>> handle(ShellContext ctx, String? service) =>
      storage.list(
        scopeOf(ctx),
        service: service == null ? null : key(service, 'service'),
      );
}

class DeleteDraftHandler extends CapabilityHandler<DraftRef, bool>
    with _Drafts {
  @override
  ShellCapability<DraftRef, bool> get capability => Capabilities.deleteDraft;

  @override
  Future<bool> handle(ShellContext ctx, DraftRef request) => storage.delete(
    scopeOf(ctx),
    key(request.service, 'service'),
    key(request.id, 'id'),
  );
}

class ClearDraftsHandler extends CapabilityHandler<String?, int> with _Drafts {
  @override
  ShellCapability<String?, int> get capability => Capabilities.clearDrafts;

  @override
  Future<int> handle(ShellContext ctx, String? service) {
    final scope = scopeOf(ctx);
    return storage.clear(
      userId: scope.userId,
      miniAppId: scope.miniAppId,
      service: service == null ? null : key(service, 'service'),
    );
  }
}

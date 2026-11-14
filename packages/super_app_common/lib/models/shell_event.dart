import '../capabilities/calls.dart';
import '../capabilities/outbox.dart';

/// Base class for all events coming from the native shell.
sealed class ShellEvent {
  const ShellEvent();
}

/// Event for when a picture is taken.
class PictureTakenEvent extends ShellEvent {
  /// The base66-encoded image data.
  final String base64Data;
  PictureTakenEvent(this.base64Data);
}

/// Event for when the scanner gets a result.
class ScannerResultEvent extends ShellEvent {
  /// The string data from the scanner (e.g., QR code content).
  final String scanData;
  ScannerResultEvent(this.scanData);
}

/// Event for when location is received.
class LocationUpdateEvent extends ShellEvent {
  final double latitude;
  final double longitude;
  LocationUpdateEvent(this.latitude, this.longitude);
}

class FileSaveResultEvent extends ShellEvent {
  final String result;
  FileSaveResultEvent(this.result);
}

/// Event for when a URI is launched.
class LaunchUriEvent extends ShellEvent {
  final Uri uri;
  LaunchUriEvent(this.uri);
}

/// An outbox item was sent or failed, possibly while the mini app was
/// closed (delivered the next time it opens via `listOutbox`).
class OutboxChangedEvent extends ShellEvent {
  final OutboxItem item;
  OutboxChangedEvent(this.item);
}

/// The shell asks the open mini app to show [route] (a path such as
/// `/settings?tab=privacy`), e.g. from a deep link. The mini app decides
/// whether and how to navigate; unknown routes can be ignored.
class NavigateEvent extends ShellEvent {
  final String route;
  NavigateEvent(this.route);
}

/// The shell's signed-in user changed (sign-out, or another account).
/// Drop anything tied to the previous user: the mini app's own server
/// session, cached tokens and user data. [userId] is null when signed out.
class SessionChangedEvent extends ShellEvent {
  final String? userId;
  SessionChangedEvent(this.userId);
}

/// The mini app was closed but keeps running in the background
/// ([visible] false), or was reopened ([visible] true). While hidden, pause
/// timers, media and location, and expect UI capabilities (scanner, pickers,
/// consent) to fail with `notSupported`.
class VisibilityChangedEvent extends ShellEvent {
  final bool visible;
  VisibilityChangedEvent(this.visible);
}

/// CallKit / ConnectionService (or the mini app) changed a call.
class CallActionEvent extends ShellEvent {
  const CallActionEvent(this.action, this.call);
  final CallAction action;
  final CallInfo call;

  Map<String, Object?> toJson() => {'action': action.name, ...call.toJson()};

  factory CallActionEvent.fromJson(Object? json) {
    final map = Map<String, Object?>.from(json as Map);
    return CallActionEvent(
      CallAction.values.asNameMap()[map['action'] as String?] ??
          CallAction.incoming,
      CallInfo.fromJson(map),
    );
  }
}

/// Something the host passes on to the mini app, such as a realtime push
/// from the server. [topic] names it (`changed` when a record the mini app
/// may show was created or updated); [data] is free-form JSON.
class HostMessageEvent extends ShellEvent {
  const HostMessageEvent(this.topic, [this.data = const {}]);

  final String topic;
  final Map<String, Object?> data;

  Map<String, Object?> toJson() => {'topic': topic, 'data': data};

  factory HostMessageEvent.fromJson(Object? json) {
    final map = Map<String, Object?>.from(json as Map);
    final data = map['data'];
    return HostMessageEvent(
      '${map['topic'] ?? ''}',
      data is Map ? Map<String, Object?>.from(data) : const {},
    );
  }
}

/// Event for when a non-fatal error occurs in the bridge.
class ShellErrorEvent extends ShellEvent {
  final String message;
  final Object? error;
  ShellErrorEvent(this.message, [this.error]);

  @override
  String toString() => 'ShellErrorEvent: $message ${error ?? ''}';
}

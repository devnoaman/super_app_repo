import 'dart:async';

import 'package:super_app_common/models/shell_event.dart';

/// One message for one mini app, as [SuperAppMessages.send] queued it.
class HostMessage {
  const HostMessage(this.miniAppId, this.event);

  final String miniAppId;
  final HostMessageEvent event;
}

/// Passes things the host learns on to the mini apps that are open.
///
/// The host app owns its realtime connection; when the server says a record
/// changed, it calls [send] with the mini app that shows it. Every open
/// `MiniAppHostScreen` of that mini app (in front or kept alive) delivers the
/// message, which arrives in the mini app as `shell.hostMessages(topic)`.
/// Nothing is stored: a mini app that is not open reloads on its next start.
abstract final class SuperAppMessages {
  static final _messages = StreamController<HostMessage>.broadcast();

  /// Every message sent, for host screens to filter by mini app.
  static Stream<HostMessage> get messages => _messages.stream;

  /// Sends [topic] with [data] to the mini app [miniAppId], if it is open.
  static void send(
    String miniAppId,
    String topic, [
    Map<String, Object?> data = const {},
  ]) {
    if (miniAppId.isEmpty || topic.isEmpty) return;
    _messages.add(HostMessage(miniAppId, HostMessageEvent(topic, data)));
  }
}

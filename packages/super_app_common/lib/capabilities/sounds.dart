/// Whether notifications from a mini app play a sound.
///
/// Two switches decide it. The host's own switch ([hostEnabled]) mutes the
/// host and every mini app; the mini app's switch ([enabled]) mutes that mini
/// app only. Notifications still arrive either way; only the sound stops.
class NotificationSound {
  const NotificationSound({required this.enabled, required this.hostEnabled});

  /// This mini app's own switch.
  final bool enabled;

  /// The host's switch, which overrides every mini app's.
  final bool hostEnabled;

  /// True when this mini app's notifications play a sound.
  bool get plays => enabled && hostEnabled;

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'hostEnabled': hostEnabled,
  };

  factory NotificationSound.fromJson(Object? json) {
    final map = Map<String, Object?>.from(json as Map);
    return NotificationSound(
      enabled: map['enabled'] != false,
      hostEnabled: map['hostEnabled'] != false,
    );
  }
}

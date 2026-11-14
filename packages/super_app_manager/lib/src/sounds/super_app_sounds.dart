import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:super_app_common/super_app_common.dart';

/// Which notification sounds the host plays.
///
/// Two levels of switch, kept on the device:
/// * the host's own ([hostEnabled]): off mutes the host and every mini app;
/// * one per mini app ([enabledFor]): off mutes that mini app only. A mini
///   app changes its own through the `setNotificationSound` capability.
///
/// Notifications are still delivered and listed when muted; only their sound
/// stops. Call [load] once at startup (`SuperAppAlarms.start` does).
abstract final class SuperAppSounds {
  static SoundSettingsStorage storage = FileSoundSettingsStorage();

  static bool _host = true;
  static final _muted = <String>{};
  static Future<void>? _loading;

  /// Bumps whenever a switch changes, for settings screens to rebuild.
  static final revision = ValueNotifier<int>(0);

  /// Reads the saved switches. Safe to call more than once.
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final saved = await storage.read();
    if (saved == null) return;
    _host = saved.host;
    _muted
      ..clear()
      ..addAll(saved.muted);
    revision.value++;
  }

  /// The host's switch.
  static bool get hostEnabled => _host;

  /// A mini app's own switch.
  static bool enabledFor(String miniAppId) => !_muted.contains(miniAppId);

  /// True when a notification from [miniAppId] (or from the host itself,
  /// when null) should play a sound.
  static bool plays([String? miniAppId]) =>
      _host && (miniAppId == null || !_muted.contains(miniAppId));

  /// Both switches as a mini app sees them.
  static NotificationSound stateFor(String miniAppId) =>
      NotificationSound(enabled: enabledFor(miniAppId), hostEnabled: _host);

  static Future<void> setHostEnabled(bool enabled) async {
    await load();
    if (_host == enabled) return;
    _host = enabled;
    await _save();
  }

  static Future<void> setEnabledFor(String miniAppId, bool enabled) async {
    await load();
    final changed = enabled ? _muted.remove(miniAppId) : _muted.add(miniAppId);
    if (changed) await _save();
  }

  static Future<void> _save() async {
    revision.value++;
    await storage.write(SoundSettings(host: _host, muted: {..._muted}));
  }

  @visibleForTesting
  static void debugReset() {
    _host = true;
    _muted.clear();
    _loading = null;
    storage = MemorySoundSettingsStorage();
  }
}

class SoundSettings {
  const SoundSettings({this.host = true, this.muted = const {}});

  final bool host;
  final Set<String> muted;

  Map<String, Object?> toJson() => {'host': host, 'muted': muted.toList()};

  factory SoundSettings.fromJson(Object? json) {
    final map = Map<String, Object?>.from(json as Map);
    final muted = map['muted'];
    return SoundSettings(
      host: map['host'] != false,
      muted: muted is List ? {for (final id in muted) '$id'} : const {},
    );
  }
}

/// Where [SuperAppSounds] keeps its switches.
abstract class SoundSettingsStorage {
  Future<SoundSettings?> read();
  Future<void> write(SoundSettings settings);
}

/// One JSON file in the app's support directory. Default.
class FileSoundSettingsStorage implements SoundSettingsStorage {
  FileSoundSettingsStorage({this.fileName = 'super_app_sounds.json'});

  final String fileName;

  @override
  Future<SoundSettings?> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      return SoundSettings.fromJson(jsonDecode(await file.readAsString()));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(SoundSettings settings) async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(jsonEncode(settings.toJson()), flush: true);
      await temp.rename(file.path);
    } catch (error) {
      debugPrint('SuperAppSounds: could not save ($error)');
    }
  }

  Future<File> _file() async {
    final root = await getApplicationSupportDirectory();
    return File('${root.path}/$fileName');
  }
}

/// Keeps the switches in memory only. For tests.
class MemorySoundSettingsStorage implements SoundSettingsStorage {
  SoundSettings? settings;

  @override
  Future<SoundSettings?> read() async => settings;

  @override
  Future<void> write(SoundSettings value) async => settings = value;
}

// import 'package:shared/shared.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:super_app_manager/super_app_manager.dart';
import 'package:super_app_mobile/features/home/domain/entities/mini_app.dart';

// This is a FAKE implementation for demonstration.
// In a real app, this would make an HTTP request to your server.
class HomeRepositoryImpl implements IHomeRepository {
  @override
  Future<List<MiniAppEntity>> getAvailableMiniApps() async {
    // Simulate a network delay
    await Future.delayed(const Duration(seconds: 1));

    return [
      if (_devMiniApp() case final devMiniApp?) devMiniApp,
      MiniAppEntity(
        id: 'احداث ويب',
        name: 'أحداث',
        version: '1.0.0',
        requiredVersion: '1.0.0',
        logoUrl: 'https://eu.ui-avatars.com/api/?name=Gudea+Events&size=250',
        description: 'احداث متنوعة تقدمها لكم Gudea',
        url: "https://emenu-1e0da.web.app",
        primaryColor: Color(0xff007A3D),
        requiredPermissions: [
          'camera',
          'scan',
          'location',
          'uri',
          'fileSave',
          'share',
        ],
      ),
      MiniAppEntity(
        id: 'Dummy Mini App',
        version: '1.0.0',
        requiredVersion: '1.0.0',
        name: 'Dummy Mini App',
        logoUrl: 'https://eu.ui-avatars.com/api/?name=Dummy+Mini+App&size=250',
        description: 'A dummy mini app for demonstration purposes.',
        url: 'https://uofapp.web.app', // The URL we were using before
        primaryColor: const Color.fromARGB(255, 231, 224, 42),
        requiredPermissions: [
          'camera',
          'scan',
          'location',
          'uri',
          'fileSave',
          'share',
          'drafts',
          'outbox',
          'auth',
          'alarm',
          'microphone',
        ],
        authScopes: ['profile', 'phone'],
      ),
    ];
  }

  /// A locally served mini app under development, enabled with
  /// `--dart-define=DEV_MINI_APP_URL=http://localhost:55414`
  /// (see `tool/dev_mini_app.sh`).
  MiniAppEntity? _devMiniApp() {
    const devUrl = String.fromEnvironment('DEV_MINI_APP_URL');
    if (devUrl.isEmpty) return null;
    // Kept as localhost on Android too (forwarded with `adb reverse`): over
    // http only localhost is a secure context, and the emulator's 10.0.2.2
    // route is too slow for a debug build's ~1,000 module requests.
    final uri = Uri.parse(devUrl);

    return MiniAppEntity(
      id: 'dev-mini-app',
      name: 'Dev mini app',
      version: '0.0.0-dev',
      requiredVersion: '0.0.0',
      logoUrl: 'https://eu.ui-avatars.com/api/?name=Dev&size=250',
      description: uri.toString(),
      url: uri.toString(),
      primaryColor: const Color(0xff5E35B1),
      requiredPermissions: [
        'camera',
        'scan',
        'location',
        'uri',
        'fileSave',
        'share',
        'drafts',
        'outbox',
        'auth',
        'alarm',
        'microphone',
        'payment',
      ],
      authScopes: ['profile', 'phone'],
      offline: _devBundle(),
    );
  }

  /// A bundle from `tool/pack_mini_app.sh`, set with the
  /// `DEV_MINI_APP_BUNDLE_*` defines it prints.
  OfflineBundle? _devBundle() {
    const url = String.fromEnvironment('DEV_MINI_APP_BUNDLE_URL');
    if (url.isEmpty) return null;
    var uri = Uri.parse(url);
    if (Platform.isAndroid &&
        (uri.host == 'localhost' || uri.host == '127.0.0.1')) {
      uri = uri.replace(host: '10.0.2.2');
    }
    return OfflineBundle(
      url: uri.toString(),
      version: const String.fromEnvironment('DEV_MINI_APP_BUNDLE_VERSION'),
      sha256: const String.fromEnvironment('DEV_MINI_APP_BUNDLE_SHA256'),
    );
  }
}

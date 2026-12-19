import 'package:material_ui/material_ui.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/media/webview_media.dart';
import 'package:super_app_manager/super_app_manager.dart';

MiniAppEntity _app({List<String> permissions = const ['microphone', 'camera']}) =>
    MiniAppEntity(
      id: 'events',
      name: 'Events',
      url: 'https://events.example.com',
      version: '1.0.0',
      requiredVersion: '1.0.0',
      requiredPermissions: permissions,
      primaryColor: Colors.teal,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SuperAppPermissions.consent = InMemoryPermissionConsentStore();
    WebViewMedia.requestOs = (_) async => true;
  });

  tearDown(() {
    WebViewMedia.requestOs = null;
  });

  test('maps WebView resources to catalog permissions', () {
    expect(
      WebViewMedia.catalogPermissionsFor(PermissionResourceType.MICROPHONE),
      {'microphone'},
    );
    expect(
      WebViewMedia.catalogPermissionsFor(PermissionResourceType.CAMERA),
      {'camera'},
    );
    expect(
      WebViewMedia.catalogPermissionsFor(
        PermissionResourceType.CAMERA_AND_MICROPHONE,
      ),
      {'camera', 'microphone'},
    );
  });

  test('grants microphone when catalog, consent and OS allow it', () async {
    await SuperAppPermissions.consent.grant('u1', 'events', 'microphone');
    final response = await WebViewMedia.decide(
      request: PermissionRequest(
        origin: WebUri('https://events.example.com'),
        resources: [PermissionResourceType.MICROPHONE],
      ),
      miniApp: _app(),
      config: const AppConfig(userId: 'u1', apiEndpoint: ''),
      allowedOrigins: {'https://events.example.com'},
    );
    expect(response.action, PermissionResponseAction.GRANT);
    expect(response.resources, [PermissionResourceType.MICROPHONE]);
  });

  test('denies microphone when the catalog does not list it', () async {
    final response = await WebViewMedia.decide(
      request: PermissionRequest(
        origin: WebUri('https://events.example.com'),
        resources: [PermissionResourceType.MICROPHONE],
      ),
      miniApp: _app(permissions: const ['camera']),
      config: const AppConfig(userId: 'u1', apiEndpoint: ''),
      allowedOrigins: {'https://events.example.com'},
    );
    expect(response.action, PermissionResponseAction.DENY);
  });

  test('denies another origin and iframes', () async {
    await SuperAppPermissions.consent.grant('u1', 'events', 'microphone');
    final otherOrigin = await WebViewMedia.decide(
      request: PermissionRequest(
        origin: WebUri('https://ads.example.com'),
        resources: [PermissionResourceType.MICROPHONE],
      ),
      miniApp: _app(),
      config: const AppConfig(userId: 'u1', apiEndpoint: ''),
      allowedOrigins: {'https://events.example.com'},
    );
    expect(otherOrigin.action, PermissionResponseAction.DENY);

    final iframe = await WebViewMedia.decide(
      request: PermissionRequest(
        origin: WebUri('https://events.example.com'),
        resources: [PermissionResourceType.MICROPHONE],
        frame: FrameInfo(isMainFrame: false),
      ),
      miniApp: _app(),
      config: const AppConfig(userId: 'u1', apiEndpoint: ''),
      allowedOrigins: {'https://events.example.com'},
    );
    expect(iframe.action, PermissionResponseAction.DENY);
  });
}

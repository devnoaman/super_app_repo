// This is the code for your NEW Flutter Web project (the mini-app).
// The 'js' package is no longer needed in pubspec.yaml with this approach.

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:super_app_bridge/super_app_bridge.dart';
import 'package:super_app_common/super_app_common.dart';
import 'dart:convert';

import 'package:url_launcher/url_launcher.dart';

import 'demo_shop_api.dart';
import 'events_api.dart';

import 'package:super_app_manager/super_app_manager.dart';
import 'package:super_app_payments/super_app_payments.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  // ** NEW: Fetch config before running the app **
  // Lets shell handlers show UI (sheets, pages) when running standalone.
  ShellContext.navigatorKey = navigatorKey;
  debugPrint('camera_mini_app compiled to ${kIsWasm ? 'wasm' : 'js'}');

  final service = getShellService();
  service.visibilityChanges.listen(
    (visible) => debugPrint('camera_mini_app visible: $visible'),
  );
  // final config = await service.getConfiguration();

  runApp(
    MiniApp(
      // ** NEW: Pass theme to the app **
      // config: config,
      shellService: service,
      // isShell: config != null,
    ),
  );
}

class MiniApp extends StatefulWidget {
  // final AppConfig? config;
  final ShellService shellService;
  // final bool isShell;

  const MiniApp({
    super.key,
    // required this.config,
    required this.shellService,
    // required this.isShell,
  });

  @override
  State<MiniApp> createState() => _MiniAppState();
}

class _MiniAppState extends State<MiniApp> {
  late final _scroll = ShellScrollReporter(widget.shellService);
  StreamSubscription<ShellEvent>? _events;

  @override
  void initState() {
    super.initState();
    // Deep links that target the mini app while it is already open.
    _events = widget.shellService.events.listen((event) {
      if (event is! NavigateEvent) return;
      final route = _routeFor(RouteSettings(name: event.route));
      if (route == null) return;
      navigatorKey.currentState
        ?..popUntil((r) => r.isFirst)
        ..push(route);
    });
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  /// Routes reachable by name, including from deep links. The query string
  /// (`/settings?tab=privacy`) is available as `Uri.parse(settings.name!)`.
  static Route<void>? _routeFor(RouteSettings settings) {
    final uri = Uri.tryParse(settings.name ?? '');
    return switch (uri?.path) {
      '/settings' => MaterialPageRoute(
        settings: settings,
        builder: (_) => const SettingsScreen(),
      ),
      '/profile' => MaterialPageRoute(
        settings: settings,
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Profile')),
          body: const Center(child: Text('Opened from alarm')),
        ),
      ),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilds whenever the shell pushes a new AppConfig (theme, locale, ...).
    return ValueListenableBuilder<AppConfig?>(
      valueListenable: widget.shellService.config,
      builder: (context, config, _) => MaterialApp(
        navigatorKey: navigatorKey, // ** NEW: Pass the navigator key **
        title: 'Camera App',

        theme: config?.theme == 'dark' ? ThemeData.dark() : ThemeData.light(),
        locale: Locale(config?.deviceLocale ?? 'en_US'),
        localizationsDelegates: const [
          SuperAppManagerLocalizations(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: [Locale('ar'), Locale('en')],
        navigatorObservers: [_scroll],
        builder: (context, child) => _scroll.wrap(
          widget.shellService.canDebugUpdateConfig
              ? _DevConfigOverlay(
                  shellService: widget.shellService,
                  child: child!,
                )
              : child!,
        ),

        home: widget.shellService.runtime == ShellRuntime.browser
            ? const DownloadSuperAppScreen()
            : ProfileScreen(shellService: widget.shellService),
        initialRoute: widget.shellService.launchRoute,
        onGenerateRoute: _routeFor,
      ),
    );
  }
}

/// Debug-only controls to simulate host config changes (theme, locale) when
/// the mini app runs standalone without a Super App.
class _DevConfigOverlay extends StatelessWidget {
  const _DevConfigOverlay({required this.shellService, required this.child});

  final ShellService shellService;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        PositionedDirectional(
          end: 12,
          bottom: MediaQuery.paddingOf(context).bottom + 12,
          child: Material(
            elevation: 4,
            color: Colors.deepPurple,
            shape: const StadiumBorder(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  color: Colors.white,
                  icon: const Icon(Icons.brightness_6),
                  onPressed: () => shellService.debugUpdateConfig(
                    (c) =>
                        c.copyWith(theme: c.theme == 'dark' ? 'light' : 'dark'),
                  ),
                ),
                IconButton(
                  color: Colors.white,
                  icon: const Icon(Icons.translate),
                  onPressed: () => shellService.debugUpdateConfig(
                    (c) => c.copyWith(
                      deviceLocale: c.deviceLocale == 'ar' ? 'en' : 'ar',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ** NEW: A screen to prompt the user to download the super app **
class DownloadSuperAppScreen extends StatelessWidget {
  const DownloadSuperAppScreen({super.key});

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      throw 'Could not launch $url';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Download Super App')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: SingleChildScrollView(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'To use this mini app, you need to install the Super App.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18),
                ),
                const SizedBox(height: 30),
                ElevatedButton(
                  onPressed: () =>
                      _launchUrl('https://apps.apple.com/app/your-app-id'),
                  child: const Text('Download from App Store'),
                ),
                const SizedBox(height: 10),
                ElevatedButton(
                  onPressed: () => _launchUrl(
                    'https://play.google.com/store/apps/details?id=your.package.name',
                  ),
                  child: const Text('Download from Play Store'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ** NEW: A separate widget for the settings screen **
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings view'),
        // The back button is automatically added by MaterialApp
      ),
      body: Center(
        child: Text(
          'This is the settings page.\n'
          'Route: ${ModalRoute.of(context)?.settings.name}\n'
          'Host: ${ShellService.maybeInstance?.hostId}\n'
          'Compiled to: ${kIsWasm ? 'wasm' : 'js'}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18),
        ),
      ),
    );
  }
}

class ProfileScreen extends StatefulWidget {
  final ShellService shellService;
  const ProfileScreen({super.key, required this.shellService});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Uint8List? _imageData;
  String _message = "Click a button to use a Super App capability.";

  ShellService get _shell => widget.shellService;

  /// Runs a shell call and shows its outcome in [_message].
  Future<void> _run<T>(
    String pending,
    Future<T> Function() call,
    String Function(T result) onDone,
  ) async {
    setState(() => _message = pending);
    String message;
    try {
      message = onDone(await call());
    } on ShellException catch (e) {
      debugPrint('$e');
      message = e.isCancelled ? 'Cancelled' : 'Error: ${e.message}';
    }
    if (mounted) setState(() => _message = message);
  }

  void _handleTakePhoto() =>
      _run('Opening camera...', _shell.pickImage, (image) {
        _imageData = base64Decode(image);
        return 'Photo updated successfully!';
      });

  void _handleScan() =>
      _run('Opening scanner...', _shell.scanQr, (code) => 'Scan Result: $code');

  void _handleLocation() => _run(
    'Getting location...',
    _shell.pickLocation,
    (p) => 'Location: ${p.latitude}, ${p.longitude}',
  );

  void _handleLaunchUri() => _run(
    'Launching uri...',
    () => _shell.openUri(Uri.parse("https://www.google.com")),
    (opened) => opened ? 'Launched URI' : 'Could not launch URI',
  );

  void _handleFileSave(String suggestedFileName, Uint8List data) => _run(
    'Saving file...',
    () => _shell.saveFile(suggestedFileName, data),
    (_) => 'File saved',
  );

  void _handleShare(
    String text,
    String? mimeType,
    String? subject,
    String? fileName,
    Uint8List? file,
  ) => _run(
    'Sharing...',
    () => _shell.share(
      text,
      mimeType: mimeType,
      subject: subject,
      fileName: fileName,
      bytes: file,
    ),
    (_) => 'Shared',
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // ** NEW: Add an AppBar to hold the settings button **
      appBar: AppBar(title: const Text('Profile'), actions: []),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              const SizedBox(height: 20),
              IconButton(
                icon: const Icon(Icons.settings),
                tooltip: 'Settings',
                onPressed: () {
                  // ** NEW: Navigate to the settings page **
                  Navigator.pushNamed(context, '/settings');
                },
              ),
              CircleAvatar(
                radius: 75,
                backgroundColor: Colors.grey[300],
                backgroundImage: _imageData != null
                    ? MemoryImage(_imageData!)
                    : null,
                child: _imageData == null
                    ? const Icon(Icons.person, size: 75, color: Colors.grey)
                    : null,
              ),
              const SizedBox(height: 20),
              Column(
                children: [
                  ElevatedButton.icon(
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Take Photo'),
                    onPressed: _handleTakePhoto,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 30,
                        vertical: 15,
                      ),
                      textStyle: const TextStyle(fontSize: 16),
                    ),
                  ),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.barcode_reader),
                    label: const Text('Scan Qr'),
                    onPressed: _handleScan,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 30,
                        vertical: 15,
                      ),
                      textStyle: const TextStyle(fontSize: 16),
                    ),
                  ),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.barcode_reader),
                    label: const Text('get location'),
                    onPressed: _handleLocation,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 30,
                        vertical: 15,
                      ),
                      textStyle: const TextStyle(fontSize: 16),
                    ),
                  ),
                  Text('ok11'),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.link),
                    label: const Text('launch uri'),
                    onPressed: _handleLaunchUri,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 30,
                        vertical: 15,
                      ),
                      textStyle: const TextStyle(fontSize: 16),
                    ),
                  ),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.document_scanner),
                    label: const Text('save file'),
                    onPressed: () => _handleFileSave(
                      "file2.txt",
                      Uint8List.fromList(
                        "Hello, this is a test file.".codeUnits,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 30,
                        vertical: 15,
                      ),
                      textStyle: const TextStyle(fontSize: 16),
                    ),
                  ),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.share),
                    label: const Text('share something'),
                    onPressed: () => _handleShare(
                      "Hello from Flutter Web Mini-App رثص",
                      null,
                      null,
                      null,
                      null,
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 30,
                        vertical: 15,
                      ),
                      textStyle: const TextStyle(fontSize: 16),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(_message, textAlign: TextAlign.center),
              const SizedBox(height: 30),
              const _SignInCard(),
              const SizedBox(height: 16),
              const _PaymentCard(),
              const SizedBox(height: 16),
              const _AlarmCard(),
              const SizedBox(height: 16),
              const _FeedbackDraftCard(),
              const SizedBox(height: 16),
              ValueListenableBuilder<AppConfig?>(
                valueListenable: widget.shellService.config,
                builder: (context, config, _) => config == null
                    ? const CircularProgressIndicator()
                    : Card(
                        elevation: 2,
                        child: Padding(
                          padding: const EdgeInsets.all(12.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "Shell Config:",
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              const Divider(),
                              Text(
                                "Runtime: ${widget.shellService.runtime.name}",
                              ),
                              Text("User ID: ${config.userId}"),
                              Text("Theme: ${config.theme}"),
                              Text("Locale: ${config.deviceLocale}"),
                              Text("Online: ${config.isOnline}"),
                              Text(
                                "Served from: ${Uri.base.scheme}://${Uri.base.host}",
                              ),
                            ],
                          ),
                        ),
                      ),
              ),

              SizedBox(height: 800),
            ],
          ),
        ),
      ),
    );
  }
}

/// Signs in as the Super App's user (no login screen): a one-time code for
/// a backend to redeem, or a short-lived token for direct API calls.
class _SignInCard extends StatefulWidget {
  const _SignInCard();

  @override
  State<_SignInCard> createState() => _SignInCardState();
}

class _SignInCardState extends State<_SignInCard> {
  static const _scopes = ['profile', 'phone'];
  final _shell = ShellService.instance;
  final _events = EventsApi();
  String _status = 'Not signed in';
  StreamSubscription<String?>? _sessions;

  @override
  void initState() {
    super.initState();
    _sessions = _shell.sessionChanges.listen(
      (userId) {
        _events.signOut();
        _setStatus(
        userId == null
            ? 'Signed out by the host'
            : 'Host switched to user $userId; sign in again',
        );
      },
    );
  }

  Future<void> _run(Future<String> Function() action) async {
    _setStatus('Working...');
    try {
      _setStatus(await action());
    } on ShellException catch (e) {
      _setStatus(e.isCancelled ? 'You declined' : '${e.code}: ${e.message}');
    } on EventsApiException catch (e) {
      _setStatus('$e');
    } catch (e) {
      _setStatus('Events backend unreachable at ${_events.baseUrl}: $e');
    }
  }

  void _setStatus(String status) {
    if (mounted) setState(() => _status = status);
  }

  @override
  void dispose() {
    _sessions?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sign in with the Super App',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: () => _run(() async {
                    final user = await _events.signIn(_shell, scopes: _scopes);
                    return 'Signed in to Events as ${user['name'] ?? 'unknown'}'
                        '${user['phone_number'] == null ? '' : ' (${user['phone_number']})'}'
                        '\nYour Events id: ${user['sub']}';
                  }),
                  child: const Text('Sign in'),
                ),
                OutlinedButton(
                  onPressed: () => _run(() async {
                    final token = await _shell.getAccessToken(scopes: _scopes);
                    final info = await _events.tokenInfo(token);
                    final left = token.expiresAt.difference(DateTime.now());
                    return 'Events API accepted the token for ${info['sub']} '
                        '(scope: ${info['scope']}, ${left.inMinutes} min left)';
                  }),
                  child: const Text('Call API with token'),
                ),
                TextButton(
                  onPressed: () => _run(() async {
                    await _events.signOut();
                    return 'Signed out of Events';
                  }),
                  child: const Text('Sign out'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SelectableText(_status),
          ],
        ),
      ),
    );
  }
}

/// Demo: pay 1,000 IQD in either settlement mode. The shell shows the sheet
/// and the gateway; the status line shows what this mini app's backend knows.
class _PaymentCard extends StatefulWidget {
  const _PaymentCard();

  @override
  State<_PaymentCard> createState() => _PaymentCardState();
}

class _PaymentCardState extends State<_PaymentCard> {
  final _shell = ShellService.instance;
  final _shop = DemoShopApi();

  /// Unpaid orders by mode. Trying again uses the same order, so a payment
  /// whose answer was lost can't be made twice.
  final _open = <Settlement, String>{};
  bool _busy = false;
  String _status = 'Nothing paid yet';
  StreamSubscription<String?>? _sessions;

  @override
  void initState() {
    super.initState();
    // An order belongs to the user who made it.
    _sessions = _shell.sessionChanges.listen((_) => _open.clear());
  }

  Future<void> _pay(Settlement settlement) async {
    setState(() {
      _busy = true;
      _status = 'Working...';
    });
    String status;
    try {
      final id = _open[settlement] ??= await _shop.createOrder(
        settlement,
        _shell.config.value?.userId ?? '',
      );
      final result = await _shell.requestPayment(id);
      final order = await _shop.order(id);
      if (order.status == 'paid') _open.remove(settlement);
      status =
          'Shell says: ${result.status.name}\n'
          'Backend says: ${order.status}\n'
          'Platform owes shop: ${order.platformOwesShop} IQD, '
          'shop owes platform: ${order.shopOwesPlatform} IQD';
    } on ShellException catch (e) {
      // An expired order can't be paid any more; the next try makes a new one.
      if (e.message == 'order_expired') _open.remove(settlement);
      status = switch (e.code) {
        ShellErrorCode.cancelled => 'Cancelled',
        ShellErrorCode.unknownCapability =>
          'This Super App has no payments. Run it with '
              '--dart-define=PAYMENTS_URL=${DemoShopApi.baseUrl}',
        _ => '${e.code}: ${e.message}',
      };
    } catch (e) {
      status =
          'Payments server unreachable at ${DemoShopApi.baseUrl}. Start it: '
          'tool/test_backends/payments_server, npm start\n$e';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _status = status;
      });
    }
  }

  @override
  void dispose() {
    _sessions?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Payment',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: _busy ? null : () => _pay(Settlement.direct),
                  child: const Text('Pay the shop'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : () => _pay(Settlement.platform),
                  child: const Text('Pay the platform'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SelectableText(_status),
          ],
        ),
      ),
    );
  }
}

/// Demo: ask the host to fire a notification in 30s, then open `/profile`
/// or a meeting URL.
class _AlarmCard extends StatefulWidget {
  const _AlarmCard();

  @override
  State<_AlarmCard> createState() => _AlarmCardState();
}

class _AlarmCardState extends State<_AlarmCard> {
  final _shell = ShellService.instance;
  String _status = 'No alarm scheduled';
  List<ScheduledAlarm> _alarms = const [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final items = await _shell.listAlarms();
      if (mounted) setState(() => _alarms = items);
    } on ShellException catch (e) {
      if (mounted) setState(() => _status = 'Alarms unavailable: ${e.code}');
    }
  }

  Future<void> _schedule({
    String? route,
    String? url,
    required String title,
  }) async {
    try {
      final alarm = await _shell.scheduleAlarm(
        at: DateTime.now().add(const Duration(seconds: 30)),
        title: title,
        body: 'From the camera mini app',
        route: route,
        url: url,
      );
      if (mounted) {
        setState(
          () => _status = 'Scheduled ${alarm.id} for ${alarm.at.toLocal()}',
        );
      }
    } on ShellException catch (e) {
      if (mounted) setState(() => _status = '${e.code}: ${e.message}');
    }
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Alarms', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: () =>
                      _schedule(route: '/profile', title: 'Open profile'),
                  child: const Text('In 30s: profile'),
                ),
                FilledButton.tonal(
                  onPressed: () => _schedule(
                    url: 'https://meet.google.com/lookup/demo',
                    title: 'Join meeting',
                  ),
                  child: const Text('In 30s: meeting link'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(_status),
            for (final alarm in _alarms)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(alarm.title),
                subtitle: Text(
                  alarm.url ?? alarm.route ?? alarm.at.toIso8601String(),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () async {
                    await _shell.cancelAlarm(alarm.id);
                    await _refresh();
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FeedbackDraftCard extends StatefulWidget {
  const _FeedbackDraftCard();

  @override
  State<_FeedbackDraftCard> createState() => _FeedbackDraftCardState();
}

class _FeedbackDraftCardState extends State<_FeedbackDraftCard> {
  static const _draftId = 'current';
  static const _service = 'feedback';
  final _shell = ShellService.instance;
  late final _drafts = _shell.drafts(_service);
  final _text = TextEditingController();
  Timer? _debounce;
  String _status = 'Loading draft...';
  List<OutboxItem> _outbox = const [];
  StreamSubscription<OutboxItem>? _outboxChanges;

  @override
  void initState() {
    super.initState();
    _restore();
    _refreshOutbox();
    _outboxChanges = _shell.outboxChanges.listen((_) => _refreshOutbox());
  }

  Future<void> _refreshOutbox() async {
    try {
      final items = await _shell.listOutbox(service: _service);
      if (mounted) setState(() => _outbox = items);
    } on ShellException catch (_) {}
  }

  Future<void> _restore() async {
    try {
      final draft = await _drafts.get(_draftId);
      _text.text = draft?.data['text'] as String? ?? '';
      _setStatus(draft == null ? 'No draft' : 'Draft restored');
    } on ShellException catch (e) {
      _setStatus('Drafts unavailable: ${e.code}');
    }
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () async {
      try {
        if (text.trim().isEmpty) {
          await _drafts.delete(_draftId);
          _setStatus('No draft');
        } else {
          await _drafts.save(_draftId, {'text': text}, title: 'Feedback');
          _setStatus('Draft saved');
        }
      } on ShellException catch (e) {
        _setStatus('Not saved: ${e.message}');
      }
    });
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _debounce?.cancel();
    try {
      await _shell.enqueueRequest(
        OutboxRequest(
          url: 'https://postman-echo.com/post',
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({'feedback': text}),
          service: _service,
        ),
      );
      await _drafts.delete(_draftId);
      _text.clear();
      _setStatus(
        _shell.isOnline ? 'Sending...' : 'Queued, sends when back online',
      );
    } on ShellException catch (e) {
      _setStatus('Not sent: ${e.message}');
    }
    _refreshOutbox();
  }

  void _setStatus(String status) {
    if (mounted) setState(() => _status = status);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _outboxChanges?.cancel();
    _text.dispose();
    super.dispose();
  }

  Widget _outboxTile(OutboxItem item) {
    final (icon, color, label) = switch (item.status) {
      OutboxStatus.pending => (
        Icons.schedule,
        Colors.orange,
        item.attempts == 0 ? 'Queued' : 'Retrying (${item.lastError})',
      ),
      OutboxStatus.sent => (
        Icons.check_circle,
        Colors.green,
        'Sent (${item.responseStatus})',
      ),
      OutboxStatus.failed => (
        Icons.error,
        Colors.red,
        'Failed: ${item.lastError}',
      ),
    };
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text(label),
      subtitle: Text(
        '${item.createdAt.hour.toString().padLeft(2, '0')}:'
        '${item.createdAt.minute.toString().padLeft(2, '0')} · ${item.id}',
      ),
      trailing: IconButton(
        tooltip: item.status == OutboxStatus.pending ? 'Cancel' : 'Clear',
        icon: const Icon(Icons.close),
        onPressed: () async {
          await _shell.removeOutboxItem(item.id);
          _refreshOutbox();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Feedback (autosaved draft)',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                ValueListenableBuilder<AppConfig?>(
                  valueListenable: _shell.config,
                  builder: (context, config, _) => (config?.isOnline ?? true)
                      ? const SizedBox.shrink()
                      : const Chip(
                          avatar: Icon(Icons.cloud_off, size: 16),
                          label: Text('Offline'),
                          visualDensity: VisualDensity.compact,
                        ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('feedback-draft'),
              controller: _text,
              onChanged: _onChanged,
              maxLines: 3,
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: Text(_status)),
                FilledButton(onPressed: _send, child: const Text('Send')),
              ],
            ),
            ..._outbox.reversed.map(_outboxTile),
          ],
        ),
      ),
    );
  }
}

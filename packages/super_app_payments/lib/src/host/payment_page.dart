import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_app_manager/super_app_manager.dart'
    show
        HostDialogCard,
        ShellSplitBar,
        SuperAppHost,
        showHostDialog;
import 'package:url_launcher/url_launcher.dart';

import 'payment_colors.dart';
import 'payment_strings.dart';

enum PaymentNavigation {
  allow,

  /// The gateway is done: close the page.
  finished,

  /// A bank or wallet app: ask, then hand it to the system.
  openApp,
  block,
}

/// Where the gateway page may go. HTTPS only, plus plain HTTP to this
/// machine in debug builds for the test server.
PaymentNavigation decidePaymentNavigation(
  Uri url,
  Uri returnUrl, {
  bool debug = kDebugMode,
}) {
  if (url.scheme == returnUrl.scheme &&
      url.host == returnUrl.host &&
      url.port == returnUrl.port &&
      url.path == returnUrl.path) {
    return PaymentNavigation.finished;
  }
  // Only the user or the host opens this super app's own links.
  if (url.scheme == SuperAppHost.deepLinkScheme.toLowerCase()) {
    return PaymentNavigation.block;
  }
  switch (url.scheme) {
    case 'https':
      return PaymentNavigation.allow;
    case 'http':
      final local = const {
        'localhost',
        '127.0.0.1',
        '10.0.2.2',
      }.contains(url.host);
      return debug && local ? PaymentNavigation.allow : PaymentNavigation.block;
    case 'about':
      return PaymentNavigation.allow;
    case 'javascript' ||
        'data' ||
        'file' ||
        'blob' ||
        'content' ||
        'intent' ||
        '':
      return PaymentNavigation.block;
    default:
      return PaymentNavigation.openApp;
  }
}

Future<void> openPaymentPage(
  BuildContext context, {
  required Uri page,
  required Uri returnUrl,
  required PaymentStrings strings,
  PaymentColors colors = const PaymentColors(),
}) {
  if (decidePaymentNavigation(page, returnUrl) != PaymentNavigation.allow) {
    throw ArgumentError.value(page.scheme, 'page', 'Not a secure page');
  }
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _PaymentPage(
        page: page,
        returnUrl: returnUrl,
        strings: strings,
        colors: colors,
      ),
    ),
  );
}

/// The gateway's own page. It has no shell bridge, and the host name stays
/// visible so the user can see who asks for their card or code.
class _PaymentPage extends StatefulWidget {
  const _PaymentPage({
    required this.page,
    required this.returnUrl,
    required this.strings,
    required this.colors,
  });

  final Uri page;
  final Uri returnUrl;
  final PaymentStrings strings;
  final PaymentColors colors;

  @override
  State<_PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<_PaymentPage> {
  late String _host = widget.page.host;
  double _progress = 0;
  bool _finished = false;
  bool _asking = false;

  void _finish() {
    if (_finished || !mounted) return;
    _finished = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_host),
        leading: IconButton(
          tooltip: widget.strings.close,
          icon: const Icon(Icons.close),
          onPressed: _finish,
        ),
      ),
      body: Column(
        children: [
          if (_progress < 1)
            LinearProgressIndicator(
              value: _progress,
              minHeight: 4,
              color: widget.colors.accent,
            ),
          Expanded(
            child: InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri.uri(widget.page)),
              initialSettings: InAppWebViewSettings(
                useShouldOverrideUrlLoading: true,
                allowFileAccess: false,
                allowContentAccess: false,
              ),
              shouldOverrideUrlLoading: (_, action) async {
                final url = action.request.url;
                if (url == null) return NavigationActionPolicy.CANCEL;
                if (!action.isForMainFrame) {
                  return NavigationActionPolicy.ALLOW;
                }
                switch (decidePaymentNavigation(url, widget.returnUrl)) {
                  case PaymentNavigation.allow:
                    return NavigationActionPolicy.ALLOW;
                  case PaymentNavigation.finished:
                    _finish();
                  case PaymentNavigation.openApp:
                    unawaited(_openApp(url));
                  case PaymentNavigation.block:
                    debugPrint('super_app_payments: blocked ${url.scheme}');
                }
                return NavigationActionPolicy.CANCEL;
              },
              // Android doesn't ask shouldOverrideUrlLoading about form
              // posts and their redirects, so check here as well.
              onLoadStart: (controller, url) {
                if (url == null || !mounted) return;
                switch (decidePaymentNavigation(url, widget.returnUrl)) {
                  case PaymentNavigation.finished:
                    _finish();
                  case PaymentNavigation.block:
                    unawaited(controller.stopLoading());
                    _finish();
                  case PaymentNavigation.allow || PaymentNavigation.openApp:
                    if (url.host.isNotEmpty) setState(() => _host = url.host);
                }
              },
              onProgressChanged: (_, progress) {
                if (mounted) setState(() => _progress = progress / 100);
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openApp(Uri url) async {
    if (_asking || !mounted) return;
    _asking = true;
    final strings = widget.strings;
    final open = await showHostDialog<bool>(
      context: context,
      builder: (context) => HostDialogCard(
        footer: ShellSplitBar(
          dismissLabel: strings.close,
          confirmLabel: strings.open,
          onDismiss: () => Navigator.of(context).pop(false),
          onConfirm: () => Navigator.of(context).pop(true),
        ),
        child: Text(
          strings.openAppQuestion(_host),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            height: 1.25,
          ),
        ),
      ),
    );
    _asking = false;
    if (open != true) return;
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (error) {
      debugPrint('super_app_payments: could not open ${url.scheme}: $error');
    }
  }
}

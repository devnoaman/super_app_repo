import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/super_app_manager.dart' show isSecureUrl;

import 'payment_provider.dart';

/// Talks to the payments backend as the signed-in user.
class HttpPaymentProvider implements SuperAppPaymentProvider {
  HttpPaymentProvider({
    required this.baseUrl,
    required this.authHeaders,
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client() {
    // It gets the user's session: never in the clear.
    if (!isSecureUrl(baseUrl)) {
      throw ArgumentError.value('$baseUrl', 'baseUrl', 'Must be https');
    }
  }

  final Uri baseUrl;

  /// The headers of `grant.userId`'s session for one request. Gets the
  /// method and URL so it can sign a DPoP proof. The backend takes the user
  /// from these.
  final Future<Map<String, String>> Function(
    PaymentGrant grant,
    String method,
    Uri url,
  )
  authHeaders;
  final Duration timeout;
  final http.Client _client;

  Uri _url(List<String> path) => baseUrl.replace(
    pathSegments: [
      ...baseUrl.pathSegments.where((s) => s.isNotEmpty),
      'v1',
      'app',
      'payments',
      ...path,
    ],
  );

  @override
  Future<PaymentOrder> load(PaymentGrant grant, String paymentId) async =>
      PaymentOrder.fromJson(await _send(grant, 'GET', _url([paymentId])));

  @override
  Future<PaymentStart> start(
    PaymentGrant grant,
    PaymentOrder order,
    PaymentMethod method,
  ) async {
    final json = await _send(grant, 'POST', _url([order.id, 'attempts']), {
      'method': method.id,
    });
    final map = json as Map;
    final page = map['redirectUrl'] as String?;
    if (page == null) return const PaymentStart.done();
    return PaymentStart.page(
      Uri.parse(page),
      Uri.parse(map['returnUrl'] as String),
    );
  }

  Future<Object?> _send(
    PaymentGrant grant,
    String method,
    Uri url, [
    Object? body,
  ]) async {
    final request = http.Request(method, url)
      ..followRedirects = false
      ..headers.addAll(await authHeaders(grant, method, url));
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(timeout);
    final status = response.statusCode;
    if (status >= 200 && status < 300) {
      return jsonDecode(utf8.decode(response.bodyBytes));
    }
    // 408 and 429 say nothing about whether the payment started.
    if (status >= 400 && status < 500 && status != 408 && status != 429) {
      throw ShellException(
        status == 401 ? ShellErrorCode.unauthenticated : ShellErrorCode.failed,
        _errorCode(response.body) ?? 'payments backend answered $status',
      );
    }
    throw http.ClientException('payments backend answered $status', url);
  }

  static String? _errorCode(String body) {
    try {
      final json = jsonDecode(body);
      return json is Map && json['error'] is String
          ? json['error'] as String
          : null;
    } on FormatException {
      return null;
    }
  }
}

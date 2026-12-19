import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:super_app_bridge/super_app_bridge.dart';
import 'package:super_app_common/super_app_common.dart';

/// Talks to the Events backend (the Node test one in
/// `tool/test_backends/events_backend`, or
/// `--dart-define=EVENTS_API=...`), following "Mini app backend spec: sign
/// in with Gudea".
class EventsApi {
  EventsApi({String? baseUrl, http.Client? client})
    : baseUrl = baseUrl ?? const String.fromEnvironment(
        'EVENTS_API',
        defaultValue: 'http://localhost:8082',
      ),
      _http = client ?? http.Client();

  final String baseUrl;
  final http.Client _http;

  /// This app's session with the Events backend, once signed in.
  String? session;

  /// The full handoff: the backend starts a login (it keeps the PKCE
  /// verifier and nonce), the shell gets a code bound to them, the backend
  /// redeems it. On `login_restart` it starts over once with a new login;
  /// a code is never sent twice.
  Future<Map<String, dynamic>> signIn(
    ShellService shell, {
    List<String> scopes = const [],
    bool retried = false,
  }) async {
    final start = await _post('/api/v1/auth/super-app/start');
    final code = await shell.authorize(
      scopes: scopes,
      codeChallenge: start['codeChallenge'] as String,
      nonce: start['nonce'] as String,
    );
    final res = await _http.post(
      Uri.parse('$baseUrl/api/v1/auth/super-app/complete'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'loginId': start['loginId'], 'code': code.code}),
    );
    final body = _decode(res);
    if (res.statusCode == 200) {
      session = body['session'] as String;
      return body['user'] as Map<String, dynamic>;
    }
    if (body['error'] == 'login_restart' && !retried) {
      return signIn(shell, scopes: scopes, retried: true);
    }
    throw EventsApiException('${body['error'] ?? res.statusCode}');
  }

  /// Flow B: what the Events API sees in a Gudea access token.
  Future<Map<String, dynamic>> tokenInfo(AccessToken token) async {
    final res = await _http.get(
      Uri.parse('$baseUrl/api/v1/token-info'),
      headers: token.authorizationHeader,
    );
    final body = _decode(res);
    if (res.statusCode != 200) {
      throw EventsApiException('${body['error'] ?? res.statusCode}');
    }
    return body;
  }

  Future<void> signOut() async {
    final s = session;
    session = null;
    if (s == null) return;
    await _http.post(
      Uri.parse('$baseUrl/api/v1/auth/logout'),
      headers: {'authorization': 'Bearer $s'},
    );
  }

  Future<Map<String, dynamic>> _post(String path) async {
    final res = await _http.post(Uri.parse('$baseUrl$path'));
    final body = _decode(res);
    if (res.statusCode != 200) {
      throw EventsApiException('${body['error'] ?? res.statusCode}');
    }
    return body;
  }

  static Map<String, dynamic> _decode(http.Response res) {
    try {
      final v = jsonDecode(res.body);
      return v is Map<String, dynamic> ? v : {};
    } on FormatException {
      return {};
    }
  }
}

class EventsApiException implements Exception {
  EventsApiException(this.error);
  final String error;
  @override
  String toString() => 'Events backend: $error';
}

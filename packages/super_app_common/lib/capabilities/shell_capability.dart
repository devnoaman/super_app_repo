/// A single operation a mini app can ask the shell to perform
/// (pick an image, share, ...).
///
/// A capability is the shared contract between the mini app (caller) and the
/// shell (handler). Requests and results cross the WebView bridge as
/// JSON-safe values, so each capability carries its own codecs.
class ShellCapability<Req, Res> {
  const ShellCapability({
    required this.name,
    required this.permission,
    required Object? Function(Req request) encodeRequest,
    required Req Function(Object? json) decodeRequest,
    required Object? Function(Res result) encodeResult,
    required Res Function(Object? json) decodeResult,
    this.nullResultIsCancel = true,
  }) : _encodeRequest = encodeRequest,
       _decodeRequest = decodeRequest,
       _encodeResult = encodeResult,
       _decodeResult = decodeResult;

  // Stored untyped: registries hold capabilities as
  // `ShellCapability<dynamic, dynamic>`, and typed function fields would fail
  // Dart's covariance check when read through that view.
  final Function _encodeRequest;
  final Function _decodeRequest;
  final Function _encodeResult;
  final Function _decodeResult;

  Object? encodeRequest(Req request) => _encodeRequest(request);
  Req decodeRequest(Object? json) => _decodeRequest(json) as Req;
  Object? encodeResult(Res result) => _encodeResult(result);
  Res decodeResult(Object? json) => _decodeResult(json) as Res;

  /// Whether a handler returning `null` means the user cancelled
  /// (pickers). False for capabilities without a result (`void`).
  final bool nullResultIsCancel;

  /// Wire name, unique across all capabilities.
  final String name;

  /// Permission the mini app must declare in `requiredPermissions`.
  final String permission;

  @override
  String toString() => 'ShellCapability($name)';
}

/// Error codes carried by [ShellException] and error envelopes.
abstract final class ShellErrorCode {
  /// The user dismissed the picker / sheet without a result.
  static const cancelled = 'cancelled';

  /// The mini app did not declare the capability's permission.
  static const permissionDenied = 'permissionDenied';

  /// The shell has no working implementation on this platform.
  static const notSupported = 'notSupported';

  /// No handler is registered for the requested capability.
  static const unknownCapability = 'unknownCapability';

  /// No user is signed in to the shell.
  static const unauthenticated = 'unauthenticated';

  /// The request is missing a required field or a field is malformed
  /// (for example `authorize` without a PKCE challenge). Fix the call;
  /// retrying it unchanged fails the same way.
  static const invalidRequest = 'invalidRequest';

  /// Anything else (handler threw, bad payload, bridge failure).
  static const failed = 'failed';
}

/// Thrown by `ShellService.invoke` when the shell reports an error.
class ShellException implements Exception {
  const ShellException(this.code, [this.message = '']);

  /// One of [ShellErrorCode].
  final String code;
  final String message;

  bool get isCancelled => code == ShellErrorCode.cancelled;

  @override
  String toString() =>
      'ShellException($code${message.isEmpty ? '' : ': $message'})';
}

/// The JSON envelopes exchanged over the bridge.
///
/// Request: `{op, payload}`.
/// Response: `{ok: true, data}` or `{ok: false, code, message}`.
abstract final class ShellEnvelope {
  static Map<String, Object?> request<Req, Res>(
    ShellCapability<Req, Res> capability,
    Req request,
  ) => {'op': capability.name, 'payload': capability.encodeRequest(request)};

  static Map<String, Object?> success(Object? data) => {
    'ok': true,
    'data': data,
  };

  static Map<String, Object?> failure(String code, [String message = '']) => {
    'ok': false,
    'code': code,
    'message': message,
  };

  /// Decodes a response envelope, throwing [ShellException] on failure.
  static Res decodeResponse<Req, Res>(
    ShellCapability<Req, Res> capability,
    Object? response,
  ) {
    if (response is! Map) {
      throw ShellException(
        ShellErrorCode.failed,
        'Malformed response for ${capability.name}: $response',
      );
    }
    if (response['ok'] == true) {
      return capability.decodeResult(response['data']);
    }
    throw ShellException(
      response['code'] as String? ?? ShellErrorCode.failed,
      response['message'] as String? ?? '',
    );
  }
}

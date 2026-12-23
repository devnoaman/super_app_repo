sealed class MiniAppStatus {
  const MiniAppStatus();
}

//   loading,
//   verifying,
//   verified,
//   unauthorized,
//   error,
class Loading extends MiniAppStatus {}

class Verifying extends MiniAppStatus {}

class Verified extends MiniAppStatus {}

enum UnauthorizedReason {
  apiKey,
  version,

  /// The catalog address isn't https (release builds).
  insecure,
}

class Unauthorized extends MiniAppStatus {
  final UnauthorizedReason reason;
  const Unauthorized(this.reason);
}

class Error extends MiniAppStatus {
  final String? message;
  const Error([this.message]);
}

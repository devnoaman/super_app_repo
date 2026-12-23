import 'package:flutter/foundation.dart';

/// Whether [uri] may carry a mini app or the user's data: https, or plain
/// http in debug builds, for dev servers.
bool isSecureUrl(Uri? uri, {bool debug = kDebugMode}) =>
    uri != null &&
    uri.host.isNotEmpty &&
    (uri.isScheme('https') || (debug && uri.isScheme('http')));

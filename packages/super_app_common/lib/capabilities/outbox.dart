enum OutboxStatus {
  /// Waiting to be sent (offline, or retrying after a failure).
  pending,

  /// The server answered 2xx.
  sent,

  /// Gave up: the server rejected it (4xx) or every attempt failed.
  failed,
}

/// An HTTP request the shell sends now if it can, or later when back online,
/// even if the mini app has been closed.
class OutboxRequest {
  const OutboxRequest({
    required this.url,
    this.method = 'POST',
    this.headers = const {},
    this.body,
    this.service,
    this.id,
    this.maxAttempts,
  });

  final String url;
  final String method;
  final Map<String, String> headers;

  /// Sent as is; set `content-type` in [headers].
  final String? body;

  /// Groups requests (e.g. `feedback`) for listing. Requests in the same
  /// service are sent in the order they were queued.
  final String? service;

  /// Reusing the id of a pending item replaces it. Also sent as the
  /// `Idempotency-Key` header (unless set), so the server can drop
  /// duplicates when a response is lost and the request is retried.
  final String? id;

  /// Defaults to the host's limit.
  final int? maxAttempts;

  Map<String, Object?> toJson() => {
    'url': url,
    'method': method,
    'headers': headers,
    'body': body,
    'service': service,
    'id': id,
    'maxAttempts': maxAttempts,
  };

  factory OutboxRequest.fromJson(Object? json) {
    final map = json as Map;
    return OutboxRequest(
      url: map['url'] as String,
      method: (map['method'] as String?) ?? 'POST',
      headers: Map<String, String>.from((map['headers'] as Map?) ?? const {}),
      body: map['body'] as String?,
      service: map['service'] as String?,
      id: map['id'] as String?,
      maxAttempts: (map['maxAttempts'] as num?)?.toInt(),
    );
  }
}

class OutboxItem {
  const OutboxItem({
    required this.id,
    required this.method,
    required this.url,
    required this.status,
    required this.attempts,
    required this.createdAt,
    required this.updatedAt,
    this.service,
    this.nextAttemptAt,
    this.lastError,
    this.responseStatus,
    this.responseBody,
    this.body,
  });

  final String id;
  final String? service;
  final String method;
  final String url;
  final OutboxStatus status;
  final int attempts;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? nextAttemptAt;
  final String? lastError;
  final int? responseStatus;

  /// Truncated; meant for showing a result, not as the source of truth.
  final String? responseBody;

  /// The request body, so a mini app can show what is still waiting.
  final String? body;

  /// [nextAttemptAt], [lastError], [responseStatus] and [responseBody] are
  /// replaced, not merged: pass them again to keep them.
  OutboxItem update({
    required OutboxStatus status,
    required DateTime updatedAt,
    int? attempts,
    DateTime? nextAttemptAt,
    String? lastError,
    int? responseStatus,
    String? responseBody,
    String? body,
  }) => OutboxItem(
    id: id,
    service: service,
    method: method,
    url: url,
    createdAt: createdAt,
    status: status,
    updatedAt: updatedAt,
    attempts: attempts ?? this.attempts,
    nextAttemptAt: nextAttemptAt,
    lastError: lastError,
    responseStatus: responseStatus,
    responseBody: responseBody,
    body: body ?? this.body,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'service': service,
    'method': method,
    'url': url,
    'status': status.name,
    'attempts': attempts,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
    'nextAttemptAt': nextAttemptAt?.millisecondsSinceEpoch,
    'lastError': lastError,
    'responseStatus': responseStatus,
    'responseBody': responseBody,
    'body': ?body,
  };

  factory OutboxItem.fromJson(Object? json) {
    final map = json as Map;
    return OutboxItem(
      id: map['id'] as String,
      service: map['service'] as String?,
      method: map['method'] as String,
      url: map['url'] as String,
      status: OutboxStatus.values.byName(map['status'] as String),
      attempts: (map['attempts'] as num).toInt(),
      createdAt: _date(map['createdAt'])!,
      updatedAt: _date(map['updatedAt'])!,
      nextAttemptAt: _date(map['nextAttemptAt']),
      lastError: map['lastError'] as String?,
      responseStatus: (map['responseStatus'] as num?)?.toInt(),
      responseBody: map['responseBody'] as String?,
      body: map['body'] as String?,
    );
  }
}

DateTime? _date(Object? millis) =>
    millis is num ? DateTime.fromMillisecondsSinceEpoch(millis.toInt()) : null;

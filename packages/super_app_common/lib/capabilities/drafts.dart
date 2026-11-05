/// A saved draft without its content, as returned by list operations.
class DraftInfo {
  const DraftInfo({
    required this.service,
    required this.id,
    required this.updatedAt,
    this.title,
    this.schemaVersion = 1,
    this.expiresAt,
  });

  /// The mini app feature the draft belongs to, e.g. `booking`.
  final String service;
  final String id;

  /// Shown in "continue where you left off" lists.
  final String? title;

  /// Version of [Draft.data]'s shape, so a mini app can migrate or drop
  /// drafts saved by an older version of itself.
  final int schemaVersion;
  final DateTime updatedAt;
  final DateTime? expiresAt;

  Map<String, Object?> toJson() => {
    'service': service,
    'id': id,
    'title': title,
    'schemaVersion': schemaVersion,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
    'expiresAt': expiresAt?.millisecondsSinceEpoch,
  };

  factory DraftInfo.fromJson(Object? json) {
    final map = json as Map;
    return DraftInfo(
      service: map['service'] as String,
      id: map['id'] as String,
      title: map['title'] as String?,
      schemaVersion: (map['schemaVersion'] as num?)?.toInt() ?? 1,
      updatedAt: _date(map['updatedAt'])!,
      expiresAt: _date(map['expiresAt']),
    );
  }
}

class Draft extends DraftInfo {
  const Draft({
    required super.service,
    required super.id,
    required super.updatedAt,
    required this.data,
    super.title,
    super.schemaVersion,
    super.expiresAt,
  });

  /// JSON-safe content (what `jsonEncode` accepts).
  final Map<String, Object?> data;

  @override
  Map<String, Object?> toJson() => {...super.toJson(), 'data': data};

  factory Draft.fromJson(Object? json) {
    final info = DraftInfo.fromJson(json);
    return Draft(
      service: info.service,
      id: info.id,
      title: info.title,
      schemaVersion: info.schemaVersion,
      updatedAt: info.updatedAt,
      expiresAt: info.expiresAt,
      data: Map<String, Object?>.from((json as Map)['data'] as Map),
    );
  }
}

class SaveDraftRequest {
  const SaveDraftRequest({
    required this.service,
    required this.id,
    required this.data,
    this.title,
    this.schemaVersion = 1,
    this.ttl,
  });

  final String service;
  final String id;
  final Map<String, Object?> data;
  final String? title;
  final int schemaVersion;

  /// Deleted automatically this long after the last save.
  final Duration? ttl;

  Map<String, Object?> toJson() => {
    'service': service,
    'id': id,
    'data': data,
    'title': title,
    'schemaVersion': schemaVersion,
    'ttlSeconds': ttl?.inSeconds,
  };

  factory SaveDraftRequest.fromJson(Object? json) {
    final map = json as Map;
    final ttl = (map['ttlSeconds'] as num?)?.toInt();
    return SaveDraftRequest(
      service: map['service'] as String,
      id: map['id'] as String,
      data: Map<String, Object?>.from(map['data'] as Map),
      title: map['title'] as String?,
      schemaVersion: (map['schemaVersion'] as num?)?.toInt() ?? 1,
      ttl: ttl == null ? null : Duration(seconds: ttl),
    );
  }
}

/// Identifies one draft of the calling mini app.
class DraftRef {
  const DraftRef(this.service, this.id);
  final String service;
  final String id;

  Map<String, Object?> toJson() => {'service': service, 'id': id};

  factory DraftRef.fromJson(Object? json) {
    final map = json as Map;
    return DraftRef(map['service'] as String, map['id'] as String);
  }
}

DateTime? _date(Object? millis) =>
    millis is num ? DateTime.fromMillisecondsSinceEpoch(millis.toInt()) : null;

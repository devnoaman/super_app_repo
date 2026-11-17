import 'dart:convert';

/// A path a mini app can be opened at: by a quick action, a home-screen
/// widget, an announcement button or a deep link.
///
/// A path without parameters and with a [title] can be offered wherever a
/// manager picks a destination. One with a parameter (`/chats/:id`) is still
/// handled by the app, but can't be picked: a picker has no value for it.
class MiniLink {
  const MiniLink(this.path, {this.title, this.titleAr});

  /// `/new`, or with parameters `/requests/:id`. Always starts with `/`.
  final String path;

  /// What a manager reads when choosing this link, in English.
  final String? title;

  /// The same in Arabic.
  final String? titleAr;

  bool get hasParameters => _segments(path).any((part) => part.startsWith(':'));

  /// Whether a manager can pick it: it needs a title and no parameters.
  bool get pickable => title != null && !hasParameters;

  /// Whether [route] (a path, with or without a query or fragment) is this
  /// link. A `:name` segment stands for any one non-empty segment.
  bool matches(String route) {
    final mine = _segments(path);
    final theirs = _segments(pathOf(route));
    if (mine.length != theirs.length) return false;
    for (var i = 0; i < mine.length; i++) {
      if (mine[i].startsWith(':')) continue;
      if (mine[i] != theirs[i]) return false;
    }
    return true;
  }

  /// A concrete path for this link, each parameter filled with [filler];
  /// used to ask a router whether it knows the link.
  String sample([String filler = 'x']) =>
      '/${_segments(path).map((part) => part.startsWith(':') ? filler : part).join('/')}';

  Map<String, Object?> toJson() => {
    'path': path,
    if (title != null) 'title': title,
    if (titleAr != null) 'titleAr': titleAr,
    if (hasParameters) 'parameters': true,
  };

  /// [route] without its query and fragment, and without a trailing `/`.
  static String pathOf(String route) {
    var value = route.trim();
    for (final mark in const ['?', '#']) {
      final at = value.indexOf(mark);
      if (at >= 0) value = value.substring(0, at);
    }
    while (value.length > 1 && value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value.isEmpty ? '/' : value;
  }

  static List<String> _segments(String path) =>
      path.split('/').where((part) => part.isNotEmpty).toList();
}

/// Every path a mini app can be opened at. One list per app: it decides
/// which deep links the app accepts, and it is what `routes.json` in the
/// app's pack says, so a manager is only offered paths that exist.
class MiniLinks {
  const MiniLinks(this.links);

  final List<MiniLink> links;

  /// The link [route] belongs to, or null.
  MiniLink? match(String route) {
    for (final link in links) {
      if (link.matches(route)) return link;
    }
    return null;
  }

  /// Whether the app can be opened at [route]. The app's home (`/`) always
  /// can, declared or not.
  bool handles(String route) {
    final value = route.trim();
    if (!value.startsWith('/') || value.startsWith('//')) return false;
    return MiniLink.pathOf(value) == '/' || match(value) != null;
  }

  List<Map<String, Object?>> toJson() => [
    for (final link in links) link.toJson(),
  ];

  /// The contents of `routes.json`: stable and readable, so a change to the
  /// links shows as a small diff.
  String encode() =>
      '${const JsonEncoder.withIndent('  ').convert({'version': 1, 'routes': toJson()})}\n';
}

import 'models.dart';

/// Fills a form template's placeholders.
///
/// | Write | Prints |
/// |---|---|
/// | `{{employee_name}}` | A value the mini app passed, HTML-escaped. Dots reach into maps: `{{employee.name}}`. Line breaks become `<br>`. |
/// | `{{@company_name}}` | A variable the manager set. |
/// | `{{@logo}}` | An image variable prints as `<img>`; inside a tag (`src="{{@logo}}"`) it prints the data URL alone. |
/// | `{{check type "annual"}}` | ☑ when `type` is `annual`, else ☐. `{{check approved}}` checks a truthy value. |
/// | `{{#if reason}}…{{else}}…{{/if}}` | Shows a part when the value is present (not null, empty, `false`, `0` or an empty list). `{{#unless x}}` is the opposite. |
/// | `{{#if type == "annual"}}` | Also compares to a quoted value (`==`, `!=`). |
/// | `{{#each items}}…{{/each}}` | Repeats for each item of a list. Inside, `{{name}}` reads the item first, then the outer data; `{{this}}` is the item; `{{$index}}` counts from 1; `{{$count}}` is the list length. |
/// | `{{! a note }}` | A comment; prints nothing. |
///
/// Missing values print nothing and are reported in
/// [FormRenderResult.missing], so the editor can warn about them.
abstract final class FormTemplateEngine {
  /// Renders [source] with [data] from the mini app and the manager's
  /// [variables]. Throws [FormTemplateException] for a malformed template.
  static FormRenderResult render(
    String source, {
    Map<String, Object?> data = const {},
    Map<String, FormVariable> variables = const {},
  }) {
    final nodes = _Parser(source).parse();
    final out = StringBuffer();
    final state = _RenderState(variables);
    _renderNodes(nodes, _Scope.root(data), out, state);
    return FormRenderResult(
      html: out.toString(),
      missing: state.missing,
      unknownVariables: state.unknownVariables,
    );
  }

  /// Throws [FormTemplateException] when [source] cannot be rendered.
  static void validate(String source) => _Parser(source).parse();

  /// Problems in [source], or empty when it renders. Never throws.
  static List<FormTemplateException> issues(String source) {
    try {
      validate(source);
      return const [];
    } on FormTemplateException catch (error) {
      return [error];
    }
  }

  /// The data keys and `@variables` that [source] uses, in order of first
  /// use. Keys used only inside `{{#each}}` are reported as they are
  /// written (relative to the item). Malformed templates return what could
  /// be read.
  static FormPlaceholders placeholders(String source) {
    final fields = <String>{};
    final variables = <String>{};
    for (final token in _tokens(source)) {
      if (token is! _Tag) continue;
      final words = _words(token.body);
      if (words.isEmpty) continue;
      void add(String path) {
        if (path.startsWith('@')) {
          if (path.length > 1) variables.add(path.substring(1));
        } else if (path != 'this' && !path.startsWith(r'$') && !_isQuoted(path)) {
          fields.add(path);
        }
      }

      final head = words.first;
      if (head.startsWith('!') || head == 'else' || head.startsWith('/')) {
        continue;
      }
      if (head == '#if' || head == '#unless' || head == '#each') {
        if (words.length > 1) add(words[1]);
      } else if (head == 'check') {
        if (words.length > 1) add(words[1]);
      } else {
        add(head);
      }
    }
    return FormPlaceholders(fields: fields.toList(), variables: variables.toList());
  }

  /// Escapes text for HTML (text content and quoted attributes).
  static String escape(String value) {
    final out = StringBuffer();
    for (final unit in value.runes) {
      switch (unit) {
        case 0x26:
          out.write('&amp;');
        case 0x3C:
          out.write('&lt;');
        case 0x3E:
          out.write('&gt;');
        case 0x22:
          out.write('&quot;');
        case 0x27:
          out.write('&#39;');
        default:
          out.writeCharCode(unit);
      }
    }
    return out.toString();
  }

  static const checked = '☑';
  static const unchecked = '☐';
}

/// The output of [FormTemplateEngine.render].
class FormRenderResult {
  const FormRenderResult({
    required this.html,
    this.missing = const {},
    this.unknownVariables = const {},
  });

  /// The filled body HTML.
  final String html;

  /// Data paths the template used that had no value.
  final Set<String> missing;

  /// `@variables` the template used that the manager has not defined.
  final Set<String> unknownVariables;
}

/// What a template uses, for editors and docs.
class FormPlaceholders {
  const FormPlaceholders({required this.fields, required this.variables});

  final List<String> fields;
  final List<String> variables;
}

/// A template that cannot be rendered: an unclosed `{{`, an `{{#if}}`
/// without `{{/if}}`, ...
class FormTemplateException implements Exception {
  const FormTemplateException(this.message, {this.offset = 0, this.line = 1});

  final String message;

  /// Character offset in the source.
  final int offset;

  /// 1-based line of [offset].
  final int line;

  @override
  String toString() => 'FormTemplateException(line $line: $message)';
}

// ─── Tokens ──────────────────────────────────────────────────────────────────

sealed class _Token {
  const _Token(this.offset);
  final int offset;
}

class _Text extends _Token {
  const _Text(super.offset, this.text);
  final String text;
}

class _Tag extends _Token {
  const _Tag(
    super.offset,
    this.body, {
    required this.inTag,
    required this.quoted,
  });
  final String body;

  /// The placeholder stands inside an HTML tag (an attribute value), not in
  /// text content.
  final bool inTag;

  /// Inside a tag, within a quoted attribute value.
  final bool quoted;
}

class _Unclosed extends _Token {
  const _Unclosed(super.offset);
}

/// Splits [source] into text and `{{ }}` tags, noting for each tag whether
/// it stands inside an HTML tag. Never throws; an unclosed `{{` becomes an
/// [_Unclosed] token.
List<_Token> _tokens(String source) {
  final tokens = <_Token>[];
  final html = _HtmlContext();
  var index = 0;
  while (index < source.length) {
    final open = source.indexOf('{{', index);
    if (open < 0) {
      final text = source.substring(index);
      html.feed(text);
      tokens.add(_Text(index, text));
      break;
    }
    if (open > index) {
      final text = source.substring(index, open);
      html.feed(text);
      tokens.add(_Text(index, text));
    }
    final close = source.indexOf('}}', open + 2);
    if (close < 0) {
      tokens.add(_Unclosed(open));
      break;
    }
    tokens.add(
      _Tag(
        open,
        source.substring(open + 2, close).trim(),
        inTag: html.inTag,
        quoted: html.quoted,
      ),
    );
    index = close + 2;
  }
  return tokens;
}

/// Tracks whether the text read so far leaves us inside `<tag ...>`.
class _HtmlContext {
  bool inTag = false;
  bool _inComment = false;
  String? _quote;
  String _tail = '';

  /// Last character in the tag that was not white space, to tell an
  /// attribute value's quote (`a="x"`) from an apostrophe in a bare word.
  String _last = '';

  bool get quoted => inTag && _quote != null;

  void feed(String text) {
    for (var i = 0; i < text.length; i++) {
      final char = text[i];
      final next = i + 1 < text.length ? text[i + 1] : '';
      if (_inComment) {
        _tail = (_tail + char);
        if (_tail.length > 3) _tail = _tail.substring(_tail.length - 3);
        if (_tail == '-->') {
          _inComment = false;
          _tail = '';
        }
        continue;
      }
      if (!inTag) {
        if (char == '<' && text.startsWith('<!--', i)) {
          _inComment = true;
          _tail = '';
          i += 3;
        } else if (char == '<' && RegExp(r'[A-Za-z/!]').hasMatch(next)) {
          inTag = true;
          _quote = null;
          _last = '<';
        }
        continue;
      }
      final quote = _quote;
      if (quote != null) {
        if (char == quote) {
          _quote = null;
          _last = char;
        }
      } else if ((char == '"' || char == "'") && _last == '=') {
        _quote = char;
      } else if (char == '>') {
        inTag = false;
      } else if (char.trim().isNotEmpty) {
        _last = char;
      }
    }
  }
}

// ─── Parser ──────────────────────────────────────────────────────────────────

sealed class _Node {
  const _Node();
}

class _TextNode extends _Node {
  const _TextNode(this.text);
  final String text;
}

class _ValueNode extends _Node {
  const _ValueNode(this.path, {required this.inTag, required this.quoted});
  final String path;
  final bool inTag;
  final bool quoted;
}

class _CheckNode extends _Node {
  const _CheckNode(this.path, this.expected);
  final String path;
  final String? expected;
}

class _Condition {
  const _Condition(this.path, {this.operator, this.operand});
  final String path;
  final String? operator;
  final String? operand;
}

class _IfNode extends _Node {
  _IfNode(this.condition, {required this.negate});
  final _Condition condition;
  final bool negate;
  final List<_Node> then = [];
  final List<_Node> otherwise = [];
}

class _EachNode extends _Node {
  _EachNode(this.path);
  final String path;
  final List<_Node> body = [];
  final List<_Node> otherwise = [];
}

class _Parser {
  _Parser(this.source);

  final String source;

  List<_Node> parse() {
    final root = <_Node>[];
    // Each frame: the block node, the list children go into, the tag name.
    final stack = <(_Node, List<_Node>, String, int)>[];
    List<_Node> target() => stack.isEmpty ? root : stack.last.$2;

    for (final token in _tokens(source)) {
      switch (token) {
        case _Text(:final text):
          if (text.isNotEmpty) target().add(_TextNode(text));
        case _Unclosed(:final offset):
          throw _error('"{{" is never closed with "}}".', offset);
        case _Tag(:final body, :final offset, :final inTag, :final quoted):
          if (body.isEmpty) throw _error('Empty placeholder "{{}}".', offset);
          if (body.startsWith('!')) continue;
          final words = _words(body);
          final head = words.first;
          if (head == '#if' || head == '#unless') {
            final node = _IfNode(
              _condition(words.skip(1).toList(), offset),
              negate: head == '#unless',
            );
            target().add(node);
            stack.add((node, node.then, head.substring(1), offset));
          } else if (head == '#each') {
            if (words.length != 2) {
              throw _error('Write {{#each list}} with one list name.', offset);
            }
            _checkPath(words[1], offset);
            final node = _EachNode(words[1]);
            target().add(node);
            stack.add((node, node.body, 'each', offset));
          } else if (head == 'else') {
            if (stack.isEmpty) {
              throw _error('{{else}} outside {{#if}} or {{#each}}.', offset);
            }
            final (node, list, name, start) = stack.removeLast();
            final otherwise = switch (node) {
              _IfNode() => node.otherwise,
              _EachNode() => node.otherwise,
              _ => throw _error('{{else}} outside a block.', offset),
            };
            if (identical(list, otherwise)) {
              throw _error('{{#$name}} has two {{else}}.', offset);
            }
            stack.add((node, otherwise, name, start));
          } else if (head.startsWith('/')) {
            final name = head.substring(1);
            if (stack.isEmpty) {
              throw _error('{{/$name}} has no opening {{#$name}}.', offset);
            }
            final open = stack.last.$3;
            if (open != name) {
              throw _error('{{/$name}} closes {{#$open}}.', offset);
            }
            stack.removeLast();
          } else if (head.startsWith('#')) {
            throw _error('Unknown block "$head".', offset);
          } else if (head == 'check') {
            if (words.length < 2 || words.length > 3) {
              throw _error(
                'Write {{check name}} or {{check name "value"}}.',
                offset,
              );
            }
            _checkPath(words[1], offset);
            String? expected;
            if (words.length == 3) {
              if (!_isQuoted(words[2])) {
                throw _error('The value to check must be in quotes.', offset);
              }
              expected = _unquote(words[2]);
            }
            target().add(_CheckNode(words[1], expected));
          } else {
            if (words.length != 1) {
              throw _error('Unknown placeholder "{{$body}}".', offset);
            }
            _checkPath(head, offset);
            target().add(_ValueNode(head, inTag: inTag, quoted: quoted));
          }
      }
    }
    if (stack.isNotEmpty) {
      final (_, _, name, offset) = stack.last;
      throw _error('{{#$name}} is never closed with {{/$name}}.', offset);
    }
    return root;
  }

  _Condition _condition(List<String> words, int offset) {
    if (words.length == 1) {
      _checkPath(words.first, offset);
      return _Condition(words.first);
    }
    if (words.length == 3 &&
        (words[1] == '==' || words[1] == '!=') &&
        _isQuoted(words[2])) {
      _checkPath(words.first, offset);
      return _Condition(
        words.first,
        operator: words[1],
        operand: _unquote(words[2]),
      );
    }
    throw _error(
      'Write {{#if name}} or {{#if name == "value"}}.',
      offset,
    );
  }

  void _checkPath(String path, int offset) {
    if (!_path.hasMatch(path)) {
      throw _error('"$path" is not a valid name.', offset);
    }
  }

  FormTemplateException _error(String message, int offset) =>
      FormTemplateException(
        message,
        offset: offset,
        line: '\n'.allMatches(source.substring(0, offset)).length + 1,
      );
}

final _path = RegExp(
  r'^(@[A-Za-z_][A-Za-z0-9_\-]*|this|\$index|\$count|[A-Za-z_][A-Za-z0-9_\-]*(\.[A-Za-z0-9_\-]+)*)$',
);

/// Splits a tag body on spaces, keeping "quoted text" together.
List<String> _words(String body) {
  final words = <String>[];
  final match = RegExp(r'"[^"]*"|' "'[^']*'" r'|\S+');
  for (final m in match.allMatches(body)) {
    words.add(m.group(0)!);
  }
  return words;
}

bool _isQuoted(String word) =>
    word.length >= 2 &&
    ((word.startsWith('"') && word.endsWith('"')) ||
        (word.startsWith("'") && word.endsWith("'")));

String _unquote(String word) => word.substring(1, word.length - 1);

// ─── Rendering ───────────────────────────────────────────────────────────────

class _RenderState {
  _RenderState(this.variables);
  final Map<String, FormVariable> variables;
  final missing = <String>{};
  final unknownVariables = <String>{};
}

class _Scope {
  _Scope(this.value, this.parent, {this.index, this.count});
  _Scope.root(Map<String, Object?> data) : this(data, null);

  final Object? value;
  final _Scope? parent;
  final int? index;
  final int? count;

  /// Looks [path] up in this scope, then the outer ones.
  (bool, Object?) lookup(String path) {
    if (path == 'this') return (true, value);
    if (path == r'$index' || path == r'$count') {
      for (_Scope? scope = this; scope != null; scope = scope.parent) {
        if (scope.index != null) {
          return (true, path == r'$index' ? scope.index! + 1 : scope.count);
        }
      }
      return (false, null);
    }
    final parts = path.split('.');
    for (_Scope? scope = this; scope != null; scope = scope.parent) {
      final found = _read(scope.value, parts);
      if (found.$1) return found;
    }
    return (false, null);
  }

  static (bool, Object?) _read(Object? from, List<String> parts) {
    Object? current = from;
    for (final part in parts) {
      if (current is Map && current.containsKey(part)) {
        current = current[part];
      } else if (current is List && int.tryParse(part) != null) {
        final i = int.parse(part);
        if (i < 0 || i >= current.length) return (false, null);
        current = current[i];
      } else {
        return (false, null);
      }
    }
    return (true, current);
  }
}

void _renderNodes(
  List<_Node> nodes,
  _Scope scope,
  StringBuffer out,
  _RenderState state,
) {
  for (final node in nodes) {
    switch (node) {
      case _TextNode(:final text):
        out.write(text);
      case _ValueNode(:final path, :final inTag, :final quoted):
        out.write(_value(path, inTag, quoted, scope, state));
      case _CheckNode(:final path, :final expected):
        final (found, value) = _resolve(path, scope, state);
        if (!found || value == null) state.missing.add(path);
        final on = expected == null
            ? _truthy(value)
            : _text(value) == expected;
        out.write(on ? FormTemplateEngine.checked : FormTemplateEngine.unchecked);
      case _IfNode(:final condition, :final negate, :final then, :final otherwise):
        final (found, value) = _resolve(condition.path, scope, state);
        if (!found) state.missing.add(condition.path);
        var result = switch (condition.operator) {
          '==' => _text(value) == condition.operand,
          '!=' => _text(value) != condition.operand,
          _ => _truthy(value),
        };
        if (negate) result = !result;
        _renderNodes(result ? then : otherwise, scope, out, state);
      case _EachNode(:final path, :final body, :final otherwise):
        final (found, value) = _resolve(path, scope, state);
        if (!found) state.missing.add(path);
        final items = value is List ? value : const [];
        if (items.isEmpty) {
          _renderNodes(otherwise, scope, out, state);
        } else {
          for (var i = 0; i < items.length; i++) {
            _renderNodes(
              body,
              _Scope(items[i], scope, index: i, count: items.length),
              out,
              state,
            );
          }
        }
    }
  }
}

/// A data path from the scope, or an `@variable` from the manager's
/// variables (its value; an image's data URL). A missing variable is recorded
/// in [_RenderState.unknownVariables] and reported as found, so it is not
/// also listed as missing data.
(bool, Object?) _resolve(String path, _Scope scope, _RenderState state) {
  if (!path.startsWith('@')) return scope.lookup(path);
  final key = path.substring(1);
  final variable = state.variables[key];
  if (variable == null) {
    state.unknownVariables.add(key);
    return (true, null);
  }
  return (true, variable.isImage ? _safeImage(variable.value) : variable.value);
}

String _value(
  String path,
  bool inTag,
  bool quoted,
  _Scope scope,
  _RenderState state,
) {
  if (path.startsWith('@')) {
    final key = path.substring(1);
    final variable = state.variables[key];
    if (variable == null) {
      state.unknownVariables.add(key);
      return '';
    }
    if (variable.isImage) {
      final src = FormTemplateEngine.escape(_safeImage(variable.value));
      if (inTag) return quoted ? src : _bareAttribute(src);
      if (src.isEmpty) return src;
      final alt = FormTemplateEngine.escape(
        variable.label.isEmpty ? variable.key : variable.label,
      );
      return '<img class="sa-var sa-var-$key" src="$src" alt="$alt">';
    }
    return _escapeText(variable.value, inTag, quoted);
  }
  final (found, value) = scope.lookup(path);
  if (!found || value == null) {
    state.missing.add(path);
    return '';
  }
  return _escapeText(_text(value), inTag, quoted);
}

/// Only inline images print offline and cannot reach the network.
String _safeImage(String value) {
  final trimmed = value.trim();
  return RegExp(
        r'^data:image/(png|jpe?g|gif|webp|svg\+xml);base64,[A-Za-z0-9+/=\s]+$',
      ).hasMatch(trimmed)
      ? trimmed
      : '';
}

String _escapeText(String value, bool inTag, bool quoted) {
  final escaped = FormTemplateEngine.escape(value);
  if (inTag) return quoted ? escaped : _bareAttribute(escaped);
  return escaped.replaceAll('\r\n', '\n').replaceAll('\n', '<br>');
}

/// An unquoted attribute value (`class={{x}}`) ends at white space, so a
/// value with spaces could add attributes. Character references do not end
/// it, so white space, `=` and backticks are written as references.
String _bareAttribute(String escaped) => escaped.replaceAllMapped(
  RegExp(r'[\s=`]'),
  (match) => '&#${match.group(0)!.codeUnitAt(0)};',
);

String _text(Object? value) => switch (value) {
  null => '',
  String() => value,
  double() when value == value.roundToDouble() && value.abs() < 1e15 =>
    value.toInt().toString(),
  List() => value.map(_text).join(', '),
  _ => '$value',
};

bool _truthy(Object? value) => switch (value) {
  null => false,
  bool() => value,
  num() => value != 0,
  String() => value.isNotEmpty,
  List() => value.isNotEmpty,
  Map() => value.isNotEmpty,
  _ => true,
};

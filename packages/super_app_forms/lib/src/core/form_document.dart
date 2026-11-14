import 'models.dart';
import 'template_engine.dart';

/// A template filled and wrapped as a complete HTML page, ready to turn into
/// a PDF.
class FormDocument {
  const FormDocument({
    required this.template,
    required this.html,
    this.missing = const {},
    this.unknownVariables = const {},
  });

  final FormTemplate template;

  /// The complete document (`<!DOCTYPE html>…`).
  final String html;

  /// See [FormRenderResult.missing].
  final Set<String> missing;

  /// See [FormRenderResult.unknownVariables].
  final Set<String> unknownVariables;

  /// The Content-Security-Policy every document carries: no scripts, no
  /// network. Images and fonts must be inline (`data:`), which is also what
  /// makes a form print offline. Filled-in personal data cannot be sent
  /// anywhere by a template.
  static const contentSecurityPolicy =
      "default-src 'none'; img-src data:; style-src 'unsafe-inline'; "
      "font-src data:; base-uri 'none'; form-action 'none'";

  /// Styles every form starts from. Templates add their own in
  /// [FormTemplate.css].
  static const baseCss = '''
*,*::before,*::after{box-sizing:border-box}
html,body{margin:0;padding:0}
body{font-family:-apple-system,"Segoe UI",Roboto,"Noto Sans","Noto Sans Arabic",Tahoma,Arial,sans-serif;font-size:11pt;line-height:1.4;color:#111;-webkit-print-color-adjust:exact;print-color-adjust:exact}
img{max-width:100%}
table{border-collapse:collapse;width:100%}
.sa-var{display:inline-block;vertical-align:middle}
.sa-page-break{break-after:page;page-break-after:always}
.sa-avoid-break{break-inside:avoid;page-break-inside:avoid}
''';

  /// Fills [template] with [data] and [variables] and wraps it as a page.
  ///
  /// [margins] decides who applies the page margin: `true` writes it into
  /// CSS `@page`; leave it `false` when the PDF converter applies the margin
  /// itself (as `FormPdf` does), so it is not applied twice.
  ///
  /// Throws [FormTemplateException] for a malformed template.
  static FormDocument build(
    FormTemplate template, {
    Map<String, Object?> data = const {},
    Map<String, FormVariable> variables = const {},
    String? language,
    bool margins = false,
  }) {
    final blocked = FormTemplateRules.activeContent(template.html, template.css);
    if (blocked.isNotEmpty) {
      throw FormTemplateException(blocked.first);
    }
    final result = FormTemplateEngine.render(
      template.html,
      data: data,
      variables: variables,
    );
    final page = template.page;
    final margin = margins ? _mm(page.marginMm) : '0';
    final lang = language == null || language.isEmpty
        ? ''
        : ' lang="${FormTemplateEngine.escape(language)}"';
    final title = FormTemplateEngine.escape(template.name);
    final html = StringBuffer()
      ..write('<!DOCTYPE html><html$lang dir="${template.direction.name}">')
      ..write('<head><meta charset="utf-8">')
      ..write(
        '<meta http-equiv="Content-Security-Policy" '
        'content="$contentSecurityPolicy">',
      )
      ..write('<title>$title</title>')
      ..write('<style>')
      ..write(
        '@page{size:${_mm(page.widthMm)} ${_mm(page.heightMm)};'
        'margin:$margin}',
      )
      // Print engines (iOS, Android, browsers) lay the page out at the
      // paper width. Some converters render the screen instead, with a
      // zero-width view (printing on macOS): there the page would collapse
      // to its narrowest layout. Give the screen rendering the paper's
      // width and margin so it looks like the printed page.
      ..write(
        '@media screen{html{width:${_mm(page.widthMm)}}'
        'body{padding:${_mm(page.marginMm)}}}',
      )
      ..write(baseCss)
      ..write(_styleSafe(template.css))
      ..write('</style></head><body>')
      ..write(result.html)
      ..write('</body></html>');
    return FormDocument(
      template: template,
      html: html.toString(),
      missing: result.missing,
      unknownVariables: result.unknownVariables,
    );
  }

  static String _mm(double value) {
    final text = value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toStringAsFixed(1);
    return '${text}mm';
  }

  /// Keeps template CSS inside its `<style>` element.
  static String _styleSafe(String css) =>
      css.replaceAll(RegExp(r'</style', caseSensitive: false), r'<\/style');
}

/// Server-side checks a backend can mirror before saving a template, and the
/// editor runs as you type.
abstract final class FormTemplateRules {
  static final keyPattern = RegExp(r'^[a-z0-9][a-z0-9\-_.]{0,63}$');
  static final variableKeyPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_\-]{0,47}$');

  /// Largest inline image a variable may hold, decoded.
  static const maxImageBytes = 1024 * 1024;

  /// Elements that run code, load or navigate to another page, or link
  /// out. The content policy cannot stop navigation (`<meta refresh>`, a
  /// link), and navigation could carry the filled data off the device, so
  /// these are refused outright.
  static final blockedElements = RegExp(
    r'<\s*(script|meta|link|base|iframe|frame|frameset|object|embed|applet|form|portal|a)\b',
    caseSensitive: false,
  );

  /// Attributes that run code, navigate or fetch.
  static final blockedAttributes = RegExp(
    r'''[\s/"']((on[a-z]+)|href|xlink:href|srcset|http-equiv|action|formaction|ping|background|poster)\s*=''',
    caseSensitive: false,
  );

  /// What makes a form unsafe to print: code, navigation and links. A
  /// backend should refuse these on save; [FormDocument.build] refuses them
  /// again on the device, for templates stored before a rule existed.
  static List<String> activeContent(String html, String css) => [
    if (blockedElements.firstMatch(html) case final match?)
      'The <${match.group(1)!.toLowerCase()}> element is not allowed in a form.',
    if (blockedAttributes.firstMatch(html) case final match?)
      'The ${match.group(1)!.toLowerCase()}= attribute is not allowed in a form.',
    if (RegExp(r'javascript:', caseSensitive: false).hasMatch(html + css))
      'javascript: is not allowed in a form.',
  ];

  /// Everything that would be refused: a bad key or name, unsafe content
  /// ([activeContent]) and template syntax errors.
  static List<String> problems(FormTemplate template) => [
    if (!keyPattern.hasMatch(template.key))
      'Key must be lowercase letters, digits, "-", "_" or ".".',
    if (template.name.trim().isEmpty) 'Name is required.',
    ...activeContent(template.html, template.css),
    for (final issue in FormTemplateEngine.issues(template.html))
      'Line ${issue.line}: ${issue.message}',
  ];
}

import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../core/form_document.dart';
import '../core/models.dart';
import '../core/template_engine.dart';
import '../pdf/form_pdf.dart';
import 'form_editor_strings.dart';

/// Called by the editor's "Add image" button. Pick an image, store it as a
/// new image [FormVariable] (in your backend), and return it; the editor
/// inserts `{{@key}}` at the cursor. Return null when cancelled.
typedef FormImageAdder = Future<FormVariable?> Function();

/// Edits one [FormTemplate]: page setup, fields, HTML and CSS with insert
/// menus, live checks, and a PDF preview filled with the sample values.
///
/// Drop it into any admin app; the app keeps its own page chrome (title,
/// save button, name and key fields) and stores the template. The editor
/// reports every change through [onChanged].
///
/// It reads [template] once. To load another template, give the editor a
/// new `key`.
class FormTemplateEditor extends StatefulWidget {
  const FormTemplateEditor({
    required this.template,
    required this.onChanged,
    this.variables = const [],
    this.onAddImage,
    this.previewLanguage,
    this.previewHeight = 760,
    this.wideBreakpoint = 1000,
    this.strings,
    this.enabled = true,
    super.key,
  });

  final FormTemplate template;
  final ValueChanged<FormTemplate> onChanged;

  /// The variables templates can call with `{{@key}}`.
  final List<FormVariable> variables;
  final FormImageAdder? onAddImage;

  /// `lang` of the preview document, e.g. `ar`.
  final String? previewLanguage;
  final double previewHeight;

  /// From this width the preview sits beside the source instead of below.
  final double wideBreakpoint;
  final FormEditorStrings? strings;
  final bool enabled;

  @override
  State<FormTemplateEditor> createState() => _FormTemplateEditorState();
}

class _FormTemplateEditorState extends State<FormTemplateEditor> {
  late FormTemplate _template = widget.template;
  late final _html = TextEditingController(text: widget.template.html);
  late final _css = TextEditingController(text: widget.template.css);
  late final _margin = TextEditingController(
    text: _number(widget.template.page.marginMm),
  );
  late final List<_FieldRow> _fields = [
    for (final field in widget.template.fields) _FieldRow(field),
  ];

  Timer? _debounce;
  FormDocument? _preview;
  Object? _previewError;
  int _previewRevision = 0;

  @override
  void initState() {
    super.initState();
    _rebuildPreview();
  }

  @override
  void didUpdateWidget(covariant FormTemplateEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.variables, widget.variables) ||
        oldWidget.previewLanguage != widget.previewLanguage) {
      _schedulePreview();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _html.dispose();
    _css.dispose();
    _margin.dispose();
    for (final row in _fields) {
      row.dispose();
    }
    super.dispose();
  }

  FormEditorStrings get _strings =>
      widget.strings ?? FormEditorStrings.of(context);

  Map<String, FormVariable> get _variables => {
    for (final variable in widget.variables) variable.key: variable,
  };

  // ─── Changes ───────────────────────────────────────────────────────────────

  void _update(FormTemplate next) {
    setState(() => _template = next);
    widget.onChanged(next);
    _schedulePreview();
  }

  void _sourceChanged() => _update(
    _template.copyWith(
      html: _html.text,
      css: _css.text,
      fields: [for (final row in _fields) row.value],
    ),
  );

  void _schedulePreview() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      if (mounted) setState(_rebuildPreview);
    });
  }

  void _rebuildPreview() {
    try {
      _preview = FormDocument.build(
        _template,
        data: _template.sampleData(decode: _decodeSample),
        variables: _variables,
        language: widget.previewLanguage,
      );
      _previewError = null;
    } on FormTemplateException catch (error) {
      _preview = null;
      _previewError = error;
    }
    _previewRevision++;
  }

  static Object? _decodeSample(String sample) {
    final trimmed = sample.trim();
    if (trimmed.startsWith('[') || trimmed.startsWith('{')) {
      try {
        return jsonDecode(trimmed);
      } on FormatException {
        return sample;
      }
    }
    return sample;
  }

  void _insert(String text, {int? caretBack}) {
    final value = _html.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final next = value.text.replaceRange(start, end, text);
    final caret = start + text.length - (caretBack ?? 0);
    _html.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: caret),
    );
    _sourceChanged();
  }

  Future<void> _addImage() async {
    final add = widget.onAddImage;
    if (add == null) return;
    final variable = await add();
    if (variable == null || !mounted) return;
    _insert('{{@${variable.key}}}');
  }

  void _addField([FormTemplateField field = const FormTemplateField(key: '')]) {
    setState(() => _fields.add(_FieldRow(field)));
    _sourceChanged();
  }

  void _removeField(int index) {
    final row = _fields.removeAt(index);
    row.dispose();
    _sourceChanged();
  }

  void _addUsedFields() {
    final declared = {for (final row in _fields) row.value.key};
    final used = FormTemplateEngine.placeholders(_html.text).fields;
    final roots = {for (final path in used) path.split('.').first};
    setState(() {
      for (final key in roots) {
        if (!declared.contains(key)) _fields.add(_FieldRow(FormTemplateField(key: key)));
      }
    });
    _sourceChanged();
  }

  // ─── Checks ────────────────────────────────────────────────────────────────

  List<String> _issues() {
    final strings = _strings;
    final issues = <String>[
      for (final issue in FormTemplateEngine.issues(_template.html))
        'Line ${issue.line}: ${issue.message}',
    ];
    if (issues.isNotEmpty) return issues;
    final used = FormTemplateEngine.placeholders(_template.html);
    final declared = {for (final field in _template.fields) field.key};
    final defined = _variables.keys.toSet();
    for (final key in used.variables) {
      if (!defined.contains(key)) issues.add(strings.unknownVariable(key));
    }
    final eachScoped = _eachScoped(_template.html);
    for (final path in used.fields) {
      final root = path.split('.').first;
      if (!declared.contains(root) && !eachScoped.contains(path)) {
        issues.add(strings.undeclaredField(root));
      }
    }
    for (final field in _template.fields) {
      if (field.key.isNotEmpty && field.sample.trim().isEmpty) {
        issues.add(strings.missingSample(field.key));
      }
    }
    return issues.toSet().toList();
  }

  /// Names used only inside `{{#each}}` blocks (they read the item).
  static Set<String> _eachScoped(String html) {
    final scoped = <String>{};
    final block = RegExp(
      r'\{\{\s*#each\s+[^}]+\}\}([\s\S]*?)\{\{\s*/each\s*\}\}',
    );
    for (final match in block.allMatches(html)) {
      scoped.addAll(FormTemplateEngine.placeholders(match.group(1)!).fields);
    }
    return scoped;
  }

  // ─── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final source = _source(context);
        final preview = SizedBox(
          height: widget.previewHeight,
          child: _previewPane(context),
        );
        if (constraints.maxWidth < widget.wideBreakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [source, const SizedBox(height: 16), preview],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 11, child: source),
            const SizedBox(width: 16),
            Expanded(flex: 9, child: preview),
          ],
        );
      },
    );
  }

  Widget _source(BuildContext context) {
    final strings = _strings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(title: strings.pageSection, child: _pageSetup(strings)),
        const SizedBox(height: 12),
        _Section(
          title: strings.fieldsSection,
          help: strings.fieldsHelp,
          child: _fieldsEditor(strings),
        ),
        const SizedBox(height: 12),
        _Section(
          title: strings.templateSection,
          help: strings.templateHelp,
          child: _templateEditor(context, strings),
        ),
        const SizedBox(height: 12),
        _Section(title: strings.issuesSection, child: _issuesList(context)),
      ],
    );
  }

  Widget _pageSetup(FormEditorStrings strings) {
    final page = _template.page;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        SizedBox(
          width: 140,
          child: DropdownButtonFormField<FormPageSize>(
            initialValue: page.size,
            decoration: InputDecoration(labelText: strings.paperSize),
            items: [
              for (final size in FormPageSize.values)
                DropdownMenuItem(value: size, child: Text(size.name.toUpperCase())),
            ],
            onChanged: widget.enabled
                ? (size) => _update(
                    _template.copyWith(page: page.copyWith(size: size)),
                  )
                : null,
          ),
        ),
        SizedBox(
          width: 160,
          child: DropdownButtonFormField<FormOrientation>(
            initialValue: page.orientation,
            decoration: InputDecoration(labelText: strings.orientation),
            items: [
              DropdownMenuItem(
                value: FormOrientation.portrait,
                child: Text(strings.portrait),
              ),
              DropdownMenuItem(
                value: FormOrientation.landscape,
                child: Text(strings.landscape),
              ),
            ],
            onChanged: widget.enabled
                ? (orientation) => _update(
                    _template.copyWith(
                      page: page.copyWith(orientation: orientation),
                    ),
                  )
                : null,
          ),
        ),
        SizedBox(
          width: 120,
          child: TextField(
            controller: _margin,
            enabled: widget.enabled,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            decoration: InputDecoration(labelText: strings.marginMm),
            onChanged: (text) {
              final margin = double.tryParse(text);
              if (margin == null) return;
              _update(
                _template.copyWith(
                  page: page.copyWith(marginMm: margin.clamp(0, 50).toDouble()),
                ),
              );
            },
          ),
        ),
        SizedBox(
          width: 200,
          child: DropdownButtonFormField<FormDirection>(
            initialValue: _template.direction,
            decoration: InputDecoration(labelText: strings.direction),
            items: [
              DropdownMenuItem(
                value: FormDirection.auto,
                child: Text(strings.directionAuto),
              ),
              DropdownMenuItem(
                value: FormDirection.ltr,
                child: Text(strings.directionLtr),
              ),
              DropdownMenuItem(
                value: FormDirection.rtl,
                child: Text(strings.directionRtl),
              ),
            ],
            onChanged: widget.enabled
                ? (direction) => _update(_template.copyWith(direction: direction))
                : null,
          ),
        ),
      ],
    );
  }

  Widget _fieldsEditor(FormEditorStrings strings) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_fields.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(strings.noFields),
          ),
        for (var i = 0; i < _fields.length; i++)
          Padding(
            key: _fields[i].key,
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _fields[i].keyField,
                    enabled: widget.enabled,
                    style: _mono(context),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[A-Za-z0-9_\-]'),
                      ),
                    ],
                    decoration: InputDecoration(
                      labelText: strings.fieldKey,
                      isDense: true,
                    ),
                    onChanged: (_) => _sourceChanged(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _fields[i].label,
                    enabled: widget.enabled,
                    decoration: InputDecoration(
                      labelText: strings.fieldLabel,
                      isDense: true,
                    ),
                    onChanged: (_) => _sourceChanged(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: TextField(
                    controller: _fields[i].sample,
                    enabled: widget.enabled,
                    decoration: InputDecoration(
                      labelText: strings.fieldSample,
                      isDense: true,
                    ),
                    onChanged: (_) => _sourceChanged(),
                  ),
                ),
                IconButton(
                  tooltip: strings.removeField,
                  onPressed: widget.enabled ? () => _removeField(i) : null,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton.icon(
              onPressed: widget.enabled ? _addField : null,
              icon: const Icon(Icons.add),
              label: Text(strings.addField),
            ),
            TextButton.icon(
              onPressed: widget.enabled ? _addUsedFields : null,
              icon: const Icon(Icons.playlist_add),
              label: Text(strings.addUsedFields),
            ),
          ],
        ),
      ],
    );
  }

  Widget _templateEditor(BuildContext context, FormEditorStrings strings) {
    final fieldKeys = {
      for (final row in _fields)
        if (row.value.key.isNotEmpty) row.value.key,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _InsertMenu(
              label: strings.insertField,
              icon: Icons.data_object,
              enabled: widget.enabled && fieldKeys.isNotEmpty,
              items: [
                for (final key in fieldKeys) (key, () => _insert('{{$key}}')),
              ],
            ),
            _InsertMenu(
              label: strings.insertVariable,
              icon: Icons.alternate_email,
              enabled: widget.enabled && widget.variables.isNotEmpty,
              items: [
                for (final variable in widget.variables)
                  (
                    variable.label.isEmpty
                        ? '@${variable.key}'
                        : '@${variable.key} — ${variable.label}',
                    () => _insert('{{@${variable.key}}}'),
                  ),
              ],
            ),
            _InsertMenu(
              label: strings.insertBlock,
              icon: Icons.view_agenda_outlined,
              enabled: widget.enabled,
              items: [
                (
                  strings.blockCheckbox,
                  () => _insert('{{check field "value"}}'),
                ),
                (
                  strings.blockIf,
                  () => _insert('{{#if field}}\n\n{{/if}}', caretBack: 8),
                ),
                (
                  strings.blockEach,
                  () => _insert(
                    '{{#each items}}\n<tr><td>{{\$index}}</td><td>{{name}}</td></tr>\n{{/each}}',
                  ),
                ),
                (
                  strings.blockPageBreak,
                  () => _insert('<div class="sa-page-break"></div>\n'),
                ),
                (
                  strings.blockSignature,
                  () => _insert(
                    '<div class="sa-avoid-break" style="margin-top:24px">'
                    '<div style="border-bottom:1px dotted #555;height:28px"></div>'
                    '<div>Signature</div></div>\n',
                  ),
                ),
              ],
            ),
            if (widget.onAddImage != null)
              OutlinedButton.icon(
                onPressed: widget.enabled ? _addImage : null,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(strings.addImage),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _html,
          enabled: widget.enabled,
          minLines: 18,
          maxLines: 40,
          style: _mono(context),
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: strings.html,
            alignLabelWithHint: true,
          ),
          onChanged: (_) => _sourceChanged(),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _css,
          enabled: widget.enabled,
          minLines: 4,
          maxLines: 16,
          style: _mono(context),
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: strings.css,
            alignLabelWithHint: true,
          ),
          onChanged: (_) => _sourceChanged(),
        ),
      ],
    );
  }

  Widget _issuesList(BuildContext context) {
    final issues = _issues();
    final theme = Theme.of(context);
    if (issues.isEmpty) {
      return Row(
        children: [
          Icon(Icons.check_circle_outline, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(_strings.noIssues)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final issue in issues)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(issue)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _previewPane(BuildContext context) {
    final strings = _strings;
    final theme = Theme.of(context);
    final document = _preview;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 12, 8, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(strings.previewSection, style: theme.textTheme.titleSmall),
                      Text(strings.previewHelp, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: strings.refreshPreview,
                  onPressed: () => setState(_rebuildPreview),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
              child: document == null
                ? _PreviewMessage(
                    title: strings.previewFailed,
                    detail: '${_previewError ?? ''}',
                  )
                : PdfPreview(
                    key: ValueKey(_previewRevision),
                    build: (_) => _render(document),
                    initialPageFormat: FormPdf.pageFormat(document.template.page),
                    canChangePageFormat: false,
                    canChangeOrientation: false,
                    canDebug: false,
                    allowSharing: false,
                    allowPrinting: true,
                    pdfFileName: '${document.template.key}.pdf',
                    onError: (context, error) => _PreviewMessage(
                      title: strings.previewFailed,
                      detail: '$error',
                    ),
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Future<Uint8List> _render(FormDocument document) => FormPdf.convert(document);

  static TextStyle _mono(BuildContext context) =>
      (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
        fontFamily: 'monospace',
        fontFamilyFallback: const ['Menlo', 'Consolas', 'Courier New'],
        fontSize: 13,
        height: 1.45,
      );

  static String _number(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString();
}

class _FieldRow {
  _FieldRow(FormTemplateField field)
    : keyField = TextEditingController(text: field.key),
      label = TextEditingController(text: field.label),
      sample = TextEditingController(text: field.sample);

  final Key key = UniqueKey();
  final TextEditingController keyField;
  final TextEditingController label;
  final TextEditingController sample;

  FormTemplateField get value => FormTemplateField(
    key: keyField.text.trim(),
    label: label.text.trim(),
    sample: sample.text,
  );

  void dispose() {
    keyField.dispose();
    label.dispose();
    sample.dispose();
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.help});

  final String title;
  final String? help;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (help != null) ...[
              const SizedBox(height: 4),
              Text(help!, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class _InsertMenu extends StatelessWidget {
  const _InsertMenu({
    required this.label,
    required this.icon,
    required this.items,
    required this.enabled,
  });

  final String label;
  final IconData icon;
  final List<(String, VoidCallback)> items;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      menuChildren: [
        for (final (title, onPressed) in items)
          MenuItemButton(onPressed: onPressed, child: Text(title)),
      ],
      builder: (context, controller, _) => OutlinedButton.icon(
        onPressed: enabled && items.isNotEmpty
            ? () => controller.isOpen ? controller.close() : controller.open()
            : null,
        icon: Icon(icon),
        label: Text(label),
      ),
    );
  }
}

class _PreviewMessage extends StatelessWidget {
  const _PreviewMessage({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, color: theme.colorScheme.error),
            const SizedBox(height: 8),
            Text(title, style: theme.textTheme.titleSmall),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                detail,
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Data a host keeps for printable forms: templates, the variables a
/// manager sets once (company name, logos), and the library that carries
/// both to a device for offline use.
///
/// Everything here is plain Dart with `toJson` / `fromJson`, so the same
/// shapes travel from a backend to a host, into a local file, and into the
/// editor.
library;

/// Paper sizes, in millimetres (portrait).
enum FormPageSize {
  a4(210, 297),
  a5(148, 210),
  letter(215.9, 279.4),
  legal(215.9, 355.6);

  const FormPageSize(this.widthMm, this.heightMm);

  final double widthMm;
  final double heightMm;

  static FormPageSize parse(Object? value) =>
      values.asNameMap()['$value'.toLowerCase()] ?? FormPageSize.a4;
}

enum FormOrientation {
  portrait,
  landscape;

  static FormOrientation parse(Object? value) =>
      values.asNameMap()['$value'.toLowerCase()] ?? FormOrientation.portrait;
}

/// Text direction of the printed page.
enum FormDirection {
  ltr,
  rtl,

  /// Let the content decide (`dir="auto"`).
  auto;

  static FormDirection parse(Object? value) =>
      values.asNameMap()['$value'.toLowerCase()] ?? FormDirection.auto;
}

/// Paper, orientation and margin of a template.
class FormPageSetup {
  const FormPageSetup({
    this.size = FormPageSize.a4,
    this.orientation = FormOrientation.portrait,
    this.marginMm = 12,
  });

  final FormPageSize size;
  final FormOrientation orientation;

  /// The same margin on every side. 0–50 mm.
  final double marginMm;

  double get widthMm => orientation == FormOrientation.portrait
      ? size.widthMm
      : size.heightMm;

  double get heightMm => orientation == FormOrientation.portrait
      ? size.heightMm
      : size.widthMm;

  FormPageSetup copyWith({
    FormPageSize? size,
    FormOrientation? orientation,
    double? marginMm,
  }) => FormPageSetup(
    size: size ?? this.size,
    orientation: orientation ?? this.orientation,
    marginMm: marginMm ?? this.marginMm,
  );

  Map<String, Object?> toJson() => {
    'size': size.name,
    'orientation': orientation.name,
    'marginMm': marginMm,
  };

  factory FormPageSetup.fromJson(Object? json) {
    final map = json is Map ? json : const {};
    final margin = map['marginMm'];
    return FormPageSetup(
      size: FormPageSize.parse(map['size']),
      orientation: FormOrientation.parse(map['orientation']),
      marginMm: margin is num ? margin.toDouble().clamp(0, 50) : 12,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FormPageSetup &&
      other.size == size &&
      other.orientation == orientation &&
      other.marginMm == marginMm;

  @override
  int get hashCode => Object.hash(size, orientation, marginMm);
}

/// A value the mini app passes when it prints, e.g. `employee_name`.
///
/// Declaring fields documents the template for mini app developers and gives
/// the editor sample values for its preview. Placeholders that are not
/// declared still render.
class FormTemplateField {
  const FormTemplateField({required this.key, this.label = '', this.sample = ''});

  /// Name used in the template: `{{employee_name}}`.
  final String key;
  final String label;

  /// Shown in the editor preview. For a list field (`{{#each}}`), JSON.
  final String sample;

  FormTemplateField copyWith({String? key, String? label, String? sample}) => FormTemplateField(
    key: key ?? this.key,
    label: label ?? this.label,
    sample: sample ?? this.sample,
  );

  Map<String, Object?> toJson() => {
    'key': key,
    'label': label,
    'sample': sample,
  };

  factory FormTemplateField.fromJson(Object? json) {
    final map = json as Map;
    return FormTemplateField(
      key: '${map['key'] ?? ''}',
      label: '${map['label'] ?? ''}',
      sample: '${map['sample'] ?? ''}',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FormTemplateField &&
      other.key == key &&
      other.label == label &&
      other.sample == sample;

  @override
  int get hashCode => Object.hash(key, label, sample);
}

/// One printable form of one mini app, e.g. `hr` / `leave-request`.
class FormTemplate {
  const FormTemplate({
    required this.miniAppId,
    required this.key,
    required this.name,
    required this.html,
    this.css = '',
    this.page = const FormPageSetup(),
    this.direction = FormDirection.auto,
    this.fields = const [],
    this.version = 1,
    this.id,
    this.description,
    this.enabled = true,
    this.updatedAt,
  });

  /// Server id. Hosts look templates up by [miniAppId] and [key] instead.
  final String? id;

  /// Catalog id of the mini app allowed to print it.
  final String miniAppId;

  /// What the mini app asks for: `shell.printForm('leave-request', ...)`.
  final String key;
  final String name;
  final String? description;

  /// Body of the page, with placeholders. See [FormTemplateEngine].
  final String html;

  /// Extra CSS for this template.
  final String css;
  final FormPageSetup page;
  final FormDirection direction;
  final List<FormTemplateField> fields;

  /// Increases on every saved change.
  final int version;

  /// Disabled templates are not sent to devices.
  final bool enabled;
  final DateTime? updatedAt;

  FormTemplate copyWith({
    String? miniAppId,
    String? key,
    String? name,
    String? description,
    String? html,
    String? css,
    FormPageSetup? page,
    FormDirection? direction,
    List<FormTemplateField>? fields,
    int? version,
    bool? enabled,
  }) => FormTemplate(
    id: id,
    miniAppId: miniAppId ?? this.miniAppId,
    key: key ?? this.key,
    name: name ?? this.name,
    description: description ?? this.description,
    html: html ?? this.html,
    css: css ?? this.css,
    page: page ?? this.page,
    direction: direction ?? this.direction,
    fields: fields ?? this.fields,
    version: version ?? this.version,
    enabled: enabled ?? this.enabled,
    updatedAt: updatedAt,
  );

  /// Sample data from [fields], for previews. A sample that is a JSON list
  /// or object (for `{{#each}}`) is decoded by the caller if needed; here it
  /// stays a string unless [decode] is given.
  Map<String, Object?> sampleData({Object? Function(String sample)? decode}) => {
    for (final field in fields)
      if (field.key.isNotEmpty)
        field.key: decode == null ? field.sample : decode(field.sample),
  };

  Map<String, Object?> toJson() => {
    if (id != null) 'id': id,
    'miniAppId': miniAppId,
    'key': key,
    'name': name,
    if (description != null) 'description': description,
    'html': html,
    'css': css,
    'page': page.toJson(),
    'direction': direction.name,
    'fields': [for (final field in fields) field.toJson()],
    'version': version,
    'enabled': enabled,
    if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
  };

  factory FormTemplate.fromJson(Object? json) {
    final map = json as Map;
    final fields = map['fields'];
    final version = map['version'];
    return FormTemplate(
      id: map['id'] == null ? null : '${map['id']}',
      miniAppId: '${map['miniAppId'] ?? ''}',
      key: '${map['key'] ?? ''}',
      name: '${map['name'] ?? ''}',
      description: map['description'] as String?,
      html: '${map['html'] ?? ''}',
      css: '${map['css'] ?? ''}',
      page: FormPageSetup.fromJson(map['page']),
      direction: FormDirection.parse(map['direction']),
      fields: [
        if (fields is List)
          for (final field in fields)
            if (field is Map) FormTemplateField.fromJson(field),
      ],
      version: version is num ? version.toInt() : 1,
      enabled: map['enabled'] != false,
      updatedAt: DateTime.tryParse('${map['updatedAt'] ?? ''}'),
    );
  }
}

enum FormVariableKind {
  text,

  /// [FormVariable.value] is a `data:image/...;base64,` URL, so it prints
  /// with no network.
  image;

  static FormVariableKind parse(Object? value) =>
      values.asNameMap()['$value'.toLowerCase()] ?? FormVariableKind.text;
}

/// A value a manager sets once and templates call by name: `{{@logo}}`,
/// `{{@company_name}}`. Shared by every template of every mini app.
class FormVariable {
  const FormVariable({
    required this.key,
    required this.value,
    this.label = '',
    this.kind = FormVariableKind.text,
    this.updatedAt,
  });

  /// Name without the `@`.
  final String key;
  final String label;
  final FormVariableKind kind;
  final String value;
  final DateTime? updatedAt;

  bool get isImage => kind == FormVariableKind.image;

  FormVariable copyWith({
    String? key,
    String? label,
    FormVariableKind? kind,
    String? value,
  }) => FormVariable(
    key: key ?? this.key,
    label: label ?? this.label,
    kind: kind ?? this.kind,
    value: value ?? this.value,
    updatedAt: updatedAt,
  );

  Map<String, Object?> toJson() => {
    'key': key,
    'label': label,
    'kind': kind.name,
    'value': value,
    if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
  };

  factory FormVariable.fromJson(Object? json) {
    final map = json as Map;
    return FormVariable(
      key: '${map['key'] ?? ''}',
      label: '${map['label'] ?? ''}',
      kind: FormVariableKind.parse(map['kind']),
      value: '${map['value'] ?? ''}',
      updatedAt: DateTime.tryParse('${map['updatedAt'] ?? ''}'),
    );
  }
}

/// What a host downloads and keeps for offline printing: the templates of
/// the mini apps it runs, and every variable.
///
/// Wire format (what a backend returns):
///
/// ```json
/// {
///   "revision": "3f9a…",
///   "templates": [ { "miniAppId": "hr", "key": "leave-request", ... } ],
///   "variables": [ { "key": "logo", "kind": "image", "value": "data:image/png;base64,…" } ]
/// }
/// ```
///
/// [revision] changes whenever any template or variable in the response
/// changes, so a host can ask "anything new since `<revision>`?".
class FormLibrary {
  const FormLibrary({
    this.revision = '',
    this.templates = const [],
    this.variables = const [],
    this.miniAppIds = const [],
    this.syncedAt,
  });

  static const empty = FormLibrary();

  final String revision;
  final List<FormTemplate> templates;
  final List<FormVariable> variables;

  /// The mini apps this library was fetched for (set by the host).
  final List<String> miniAppIds;
  final DateTime? syncedAt;

  bool get isEmpty => templates.isEmpty && variables.isEmpty;

  /// The enabled template [key] of [miniAppId], if any.
  FormTemplate? template(String miniAppId, String key) {
    for (final template in templates) {
      if (template.enabled &&
          template.miniAppId == miniAppId &&
          template.key == key) {
        return template;
      }
    }
    return null;
  }

  List<FormTemplate> templatesOf(String miniAppId) => [
    for (final template in templates)
      if (template.enabled && template.miniAppId == miniAppId) template,
  ];

  Map<String, FormVariable> get variablesByKey => {
    for (final variable in variables) variable.key: variable,
  };

  /// This library with [update]'s templates replacing those of
  /// [update.miniAppIds], and [update]'s variables replacing all variables.
  FormLibrary merge(FormLibrary update) {
    final replaced = update.miniAppIds.toSet();
    final ids = {...miniAppIds, ...update.miniAppIds}.toList()..sort();
    return FormLibrary(
      revision: update.revision,
      templates: [
        for (final template in templates)
          if (!replaced.contains(template.miniAppId)) template,
        ...update.templates,
      ],
      variables: update.variables,
      miniAppIds: ids,
      syncedAt: update.syncedAt ?? syncedAt,
    );
  }

  FormLibrary copyWith({
    String? revision,
    List<String>? miniAppIds,
    DateTime? syncedAt,
  }) => FormLibrary(
    revision: revision ?? this.revision,
    templates: templates,
    variables: variables,
    miniAppIds: miniAppIds ?? this.miniAppIds,
    syncedAt: syncedAt ?? this.syncedAt,
  );

  Map<String, Object?> toJson() => {
    'revision': revision,
    'templates': [for (final template in templates) template.toJson()],
    'variables': [for (final variable in variables) variable.toJson()],
    'miniAppIds': miniAppIds,
    if (syncedAt != null) 'syncedAt': syncedAt!.toUtc().toIso8601String(),
  };

  factory FormLibrary.fromJson(Object? json) {
    final map = json is Map ? json : const {};
    final templates = map['templates'];
    final variables = map['variables'];
    final ids = map['miniAppIds'];
    return FormLibrary(
      revision: '${map['revision'] ?? ''}',
      templates: [
        if (templates is List)
          for (final item in templates)
            if (item is Map) FormTemplate.fromJson(item),
      ],
      variables: [
        if (variables is List)
          for (final item in variables)
            if (item is Map) FormVariable.fromJson(item),
      ],
      miniAppIds: [
        if (ids is List)
          for (final id in ids) '$id',
      ],
      syncedAt: DateTime.tryParse('${map['syncedAt'] ?? ''}'),
    );
  }
}

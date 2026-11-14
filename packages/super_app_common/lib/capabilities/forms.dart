import 'dart:convert';
import 'dart:typed_data';

/// What the shell does with a printed form.
enum PrintFormAction {
  /// Show the PDF in the host's preview, where the user can print or share
  /// it. Default.
  preview,

  /// Open the system print dialog right away.
  print,

  /// Open the share sheet with the PDF.
  share,

  /// Return the PDF to the mini app ([PrintFormResult.pdf]) without showing
  /// anything, e.g. to attach it to a request.
  pdf;

  static PrintFormAction parse(Object? value) =>
      values.asNameMap()['$value'] ?? PrintFormAction.preview;
}

/// Asks the shell to fill one of the calling mini app's form templates and
/// print it. Works offline once the host has synced its forms.
class PrintFormRequest {
  const PrintFormRequest({
    required this.form,
    this.data = const {},
    this.action = PrintFormAction.preview,
    this.fileName,
    this.language,
  });

  /// Template key, e.g. `leave-request`. The shell only looks among the
  /// calling mini app's own templates.
  final String form;

  /// Values for the template's placeholders. JSON-safe (strings, numbers,
  /// booleans, lists and maps).
  final Map<String, Object?> data;
  final PrintFormAction action;

  /// PDF file name. Defaults to the template key.
  final String? fileName;

  /// Document language (`lang`), e.g. `ar`.
  final String? language;

  Map<String, Object?> toJson() => {
    'form': form,
    'data': data,
    'action': action.name,
    'fileName': fileName,
    'language': language,
  };

  factory PrintFormRequest.fromJson(Object? json) {
    final map = json as Map;
    final data = map['data'];
    return PrintFormRequest(
      form: '${map['form'] ?? ''}',
      data: data is Map ? Map<String, Object?>.from(data) : const {},
      action: PrintFormAction.parse(map['action']),
      fileName: map['fileName'] as String?,
      language: map['language'] as String?,
    );
  }
}

/// What happened to a printed form.
class PrintFormResult {
  const PrintFormResult({
    required this.action,
    required this.fileName,
    this.pdf,
    this.templateVersion,
    this.missing = const [],
  });

  /// The action that completed.
  final PrintFormAction action;
  final String fileName;

  /// The PDF, for [PrintFormAction.pdf] only.
  final Uint8List? pdf;

  /// Version of the template that was used.
  final int? templateVersion;

  /// Placeholders the template used that [PrintFormRequest.data] did not
  /// fill. They printed empty.
  final List<String> missing;

  Map<String, Object?> toJson() => {
    'action': action.name,
    'fileName': fileName,
    'pdf': pdf == null ? null : base64Encode(pdf!),
    'templateVersion': templateVersion,
    'missing': missing,
  };

  factory PrintFormResult.fromJson(Object? json) {
    final map = json as Map;
    final pdf = map['pdf'] as String?;
    final missing = map['missing'];
    return PrintFormResult(
      action: PrintFormAction.parse(map['action']),
      fileName: '${map['fileName'] ?? ''}',
      pdf: pdf == null ? null : base64Decode(pdf),
      templateVersion: (map['templateVersion'] as num?)?.toInt(),
      missing: [
        if (missing is List)
          for (final item in missing) '$item',
      ],
    );
  }
}

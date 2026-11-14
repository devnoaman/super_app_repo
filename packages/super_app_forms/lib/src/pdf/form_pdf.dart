import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:printing/printing.dart';

import '../core/form_document.dart';
import '../core/models.dart';

/// Turns a filled template into PDF bytes on the device, with no network.
///
/// Uses the platform's own HTML engine through `package:printing`
/// (`Printing.convertHtml`): WebView on Android, WebKit on iOS and macOS. The
/// manager's preview and the phone's print therefore lay out the same way.
abstract final class FormPdf {
  /// Converts a complete document to PDF. Replace in tests, or to render on
  /// a server instead.
  static Future<Uint8List> Function(FormDocument document) convert =
      _convertWithPlatform;

  /// The paper for [page], with its margin applied by the converter.
  static PdfPageFormat pageFormat(FormPageSetup page) => PdfPageFormat(
    page.widthMm * PdfPageFormat.mm,
    page.heightMm * PdfPageFormat.mm,
    marginAll: page.marginMm * PdfPageFormat.mm,
  );

  /// Fills [template] and renders it. Throws `FormTemplateException` for a
  /// malformed template.
  static Future<FormPdfResult> render(
    FormTemplate template, {
    Map<String, Object?> data = const {},
    Map<String, FormVariable> variables = const {},
    String? language,
  }) async {
    final document = FormDocument.build(
      template,
      data: data,
      variables: variables,
      language: language,
    );
    return FormPdfResult(document: document, bytes: await convert(document));
  }

  /// Platforms whose `printing` plugin implements `convertHtml`. Asked
  /// directly: `Printing.info().canConvertHtml` is only set on macOS, although
  /// Android and iOS convert too.
  static bool get supported =>
      !kIsWeb &&
      switch (defaultTargetPlatform) {
        TargetPlatform.android ||
        TargetPlatform.iOS ||
        TargetPlatform.macOS => true,
        _ => false,
      };

  static Future<Uint8List> _convertWithPlatform(FormDocument document) async {
    if (!supported) {
      throw UnsupportedError('This platform cannot turn HTML into a PDF.');
    }
    // `convertHtml` is marked deprecated in printing 5.x without a
    // replacement, but it is still implemented and maintained on Android,
    // iOS and macOS (5.15.1 fixed it for iOS 26). It is the only on-device
    // HTML -> PDF path that needs no network. If a later version drops it,
    // replace [convert]; nothing else depends on it.
    try {
      // ignore: deprecated_member_use
      return await Printing.convertHtml(
        format: pageFormat(document.template.page),
        html: document.html,
      );
    } on MissingPluginException {
      throw UnsupportedError('This platform cannot turn HTML into a PDF.');
    }
  }
}

class FormPdfResult {
  const FormPdfResult({required this.document, required this.bytes});

  final FormDocument document;
  final Uint8List bytes;
}

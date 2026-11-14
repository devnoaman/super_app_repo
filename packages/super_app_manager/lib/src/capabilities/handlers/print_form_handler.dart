import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_forms/pdf.dart';

import '../../forms/super_app_forms.dart';
import '../../ui/super_app_manager_ui.dart';
import '../capability_handler.dart';
import '../shell_context.dart';

/// Fills one of the calling mini app's templates and previews, prints,
/// shares or returns the PDF. Rendering happens on the device, so it works
/// offline once [SuperAppForms] has synced.
class PrintFormHandler
    extends CapabilityHandler<PrintFormRequest, PrintFormResult> {
  const PrintFormHandler();

  /// Mini app whose templates a standalone mini app (no host entity) uses.
  static String? standaloneMiniAppId;

  @override
  ShellCapability<PrintFormRequest, PrintFormResult> get capability =>
      Capabilities.printForm;

  @override
  Future<PrintFormResult?> handle(
    ShellContext ctx,
    PrintFormRequest request,
  ) async {
    // The caller is the host-verified mini app, never a value from the
    // request, so a mini app can only print its own templates.
    final miniAppId = ctx.miniApp?.id ?? standaloneMiniAppId;
    if (miniAppId == null || miniAppId.isEmpty) {
      throw const ShellException(
        ShellErrorCode.notSupported,
        'Set PrintFormHandler.standaloneMiniAppId to print standalone.',
      );
    }
    if (request.form.isEmpty) {
      throw const ShellException(ShellErrorCode.failed, 'form is required.');
    }
    final template = await SuperAppForms.template(miniAppId, request.form);
    if (template == null) {
      throw ShellException(
        ShellErrorCode.failed,
        'No form "${request.form}" for "$miniAppId". Publish it, then let '
        'the host sync while online.',
      );
    }
    final library = await SuperAppForms.library();
    final FormPdfResult rendered;
    try {
      rendered = await FormPdf.render(
        template,
        data: request.data,
        variables: library.variablesByKey,
        language: request.language ?? ctx.config?.deviceLocale?.split('_').first,
      );
    } on FormTemplateException catch (error) {
      throw ShellException(
        ShellErrorCode.failed,
        'Form "${request.form}" is malformed: $error',
      );
    } on UnsupportedError catch (error) {
      throw ShellException(ShellErrorCode.notSupported, '${error.message}');
    }
    final fileName = _fileName(request.fileName ?? template.key);
    PrintFormResult result([bool withPdf = false]) => PrintFormResult(
      action: request.action,
      fileName: fileName,
      pdf: withPdf ? rendered.bytes : null,
      templateVersion: template.version,
      missing: rendered.document.missing.toList(),
    );

    switch (request.action) {
      case PrintFormAction.pdf:
        return result(true);
      case PrintFormAction.print:
        final printed = await Printing.layoutPdf(
          name: fileName,
          format: FormPdf.pageFormat(template.page),
          onLayout: (_) async => rendered.bytes,
        );
        return printed ? result() : null;
      case PrintFormAction.share:
        await Printing.sharePdf(bytes: rendered.bytes, filename: fileName);
        return result();
      case PrintFormAction.preview:
        final host = await ctx.openContext();
        if (!host.mounted) return null;
        await SuperAppManagerUi.of(host, listen: false).promptFormPreview(
          host,
          FormPreviewDetails(
            miniApp: ctx.miniApp,
            template: template,
            fileName: fileName,
            pdf: rendered.bytes,
          ),
        );
        return result();
    }
  }

  static String _fileName(String name) {
    final safe = name.trim().replaceAll(RegExp(r'[\\/:*?"<>|]+'), '-');
    final base = safe.isEmpty ? 'form' : safe;
    return base.toLowerCase().endsWith('.pdf') ? base : '$base.pdf';
  }
}

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:super_app_forms/pdf.dart';

import '../l10n/super_app_manager_strings.dart';

/// The built-in preview for `shell.printForm`: the PDF with print and share
/// actions. Hosts replace it with `SuperAppManagerUi.formPreview`.
class FormPreviewScreen extends StatelessWidget {
  const FormPreviewScreen({
    required this.title,
    required this.fileName,
    required this.pdf,
    required this.pageFormat,
    super.key,
  });

  final String title;
  final String fileName;
  final Uint8List pdf;
  final PdfPageFormat pageFormat;

  @override
  Widget build(BuildContext context) {
    final strings = SuperAppManagerStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        leading: IconButton(
          tooltip: strings.close,
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: PdfPreview(
        build: (_) async => pdf,
        initialPageFormat: pageFormat,
        pdfFileName: fileName,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        allowPrinting: true,
        allowSharing: true,
      ),
    );
  }
}

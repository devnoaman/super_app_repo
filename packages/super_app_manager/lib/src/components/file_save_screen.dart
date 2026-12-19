import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:super_app_manager/src/l10n/super_app_manager_strings.dart';

import '../presentation/host_chrome.dart';
import '../utils/app_files.dart';

class FileSaveScreen extends StatefulWidget {
  const FileSaveScreen({
    super.key,
    required this.suggestedFileName,
    required this.data,
    this.accentColor,
    required this.ctx,
  });

  final String suggestedFileName;
  final File data;
  final BuildContext ctx;
  final Color? accentColor;

  @override
  State<FileSaveScreen> createState() => _FileSaveScreenState();
}

class _FileSaveScreenState extends State<FileSaveScreen> {
  late final TextEditingController _nameController;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.suggestedFileName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String get _fileSize {
    final bytes = widget.data.lengthSync();
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _onSave() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await saveToAppFiles(
        _nameController.text,
        widget.data.readAsBytesSync(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('Error saving file: $e');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = context.samStrings.saveFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = context.samStrings;
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    final tone = HostTone.of(
      context,
      widget.accentColor ?? HostTone.hostInk,
    );

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  strings.saveFile,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _fileSize,
                  style: TextStyle(fontSize: 13, color: muted),
                ),
                const SizedBox(height: 16),
                HostField(
                  tone: tone,
                  controller: _nameController,
                  label: strings.fileName,
                  enabled: !_saving,
                  errorText: _error,
                  onSubmitted: (_) => _onSave(),
                ),
              ],
            ),
          ),
          ShellSplitBar(
            dismissLabel: strings.cancel,
            confirmLabel: strings.saveFile,
            onDismiss: _saving
                ? null
                : () => Navigator.of(widget.ctx).pop(false),
            onConfirm: _saving ? null : _onSave,
            confirmLoading: _saving,
          ),
        ],
      ),
    );
  }
}

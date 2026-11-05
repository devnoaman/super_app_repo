import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:super_app_common/super_app_common.dart';

/// Saves [bytes] as [fileName] in the app's `Documents/files` folder (visible
/// in the Files app on iOS; app-private on Android/desktop).
Future<File> saveToAppFiles(String fileName, Uint8List bytes) async {
  final docs = await getApplicationDocumentsDirectory();
  return writeFileIn('${docs.path}/files', fileName, bytes);
}

/// Saves [bytes] as [fileName] in the temporary directory.
Future<File> saveToTempFiles(String fileName, Uint8List bytes) async {
  final temp = await getTemporaryDirectory();
  return writeFileIn(temp.path, fileName, bytes);
}

/// Writes [bytes] to [fileName] directly inside [directory], creating it if
/// needed. File names come from mini apps (or users), so anything other than
/// a single plain path segment throws [ShellException] before touching disk.
Future<File> writeFileIn(
  String directory,
  String fileName,
  List<int> bytes,
) async {
  validateFileName(fileName);
  final dir = p.normalize(p.absolute(directory));
  final target = p.normalize(p.join(dir, fileName));
  if (p.dirname(target) != dir) {
    throw ShellException(ShellErrorCode.failed, 'Invalid file name');
  }
  await Directory(dir).create(recursive: true);
  return File(target).writeAsBytes(bytes);
}

/// Throws [ShellException] unless [name] is a single path segment: not empty,
/// not `.` or `..`, no `/` or `\`, no control characters, at most 255
/// characters.
void validateFileName(String name) {
  String? problem;
  if (name.trim().isEmpty) {
    problem = 'is empty';
  } else if (name == '.' || name == '..') {
    problem = 'is a directory reference';
  } else if (name.contains('/') || name.contains(r'\')) {
    problem = 'contains a path separator';
  } else if (name.codeUnits.any((c) => c < 0x20 || c == 0x7F)) {
    problem = 'contains a control character';
  } else if (name.length > 255) {
    problem = 'is longer than 255 characters';
  }
  if (problem != null) {
    throw ShellException(ShellErrorCode.failed, 'File name $problem');
  }
}

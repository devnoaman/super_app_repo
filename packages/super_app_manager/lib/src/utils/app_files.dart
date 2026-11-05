import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Saves [bytes] as [fileName] in the app's `Documents/files` folder (visible
/// in the Files app on iOS; app-private on Android/desktop).
Future<File> saveToAppFiles(String fileName, Uint8List bytes) async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory('${docs.path}/files');
  if (!await dir.exists()) await dir.create(recursive: true);
  return File('${dir.path}/$fileName').writeAsBytes(bytes);
}

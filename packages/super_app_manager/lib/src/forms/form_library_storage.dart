import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:super_app_forms/super_app_forms.dart';

/// Where the host keeps its synced [FormLibrary] between launches.
abstract class FormLibraryStorage {
  const FormLibraryStorage();

  Future<FormLibrary?> read();
  Future<void> write(FormLibrary library);
  Future<void> clear();
}

/// One JSON file in the app's support directory. Default.
class FileFormLibraryStorage extends FormLibraryStorage {
  FileFormLibraryStorage({this.fileName = 'super_app_forms.json'});

  final String fileName;

  @override
  Future<FormLibrary?> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      return FormLibrary.fromJson(jsonDecode(await file.readAsString()));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(FormLibrary library) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(library.toJson()), flush: true);
    await temp.rename(file.path);
  }

  @override
  Future<void> clear() async {
    try {
      final file = await _file();
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  Future<File> _file() async {
    final root = await getApplicationSupportDirectory();
    return File('${root.path}/$fileName');
  }
}

/// Keeps the library in memory only. For tests.
class MemoryFormLibraryStorage extends FormLibraryStorage {
  MemoryFormLibraryStorage([this.library]);

  FormLibrary? library;

  @override
  Future<FormLibrary?> read() async => library;

  @override
  Future<void> write(FormLibrary library) async => this.library = library;

  @override
  Future<void> clear() async => library = null;
}

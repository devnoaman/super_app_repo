import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/utils/app_files.dart';

void main() {
  late Directory root;
  late Directory files;
  late File victim;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('app_files_test');
    files = Directory(p.join(root.path, 'files'));
    victim = File(p.join(root.path, 'victim.txt'))..writeAsStringSync('safe');
  });

  tearDown(() => root.delete(recursive: true));

  const traversal = [
    '../victim.txt',
    '..',
    '.',
    'sub/../../victim.txt',
    r'..\victim.txt',
    'a/b.txt',
    '/etc/passwd',
    '',
    '   ',
    'evil\u0000.txt',
    'line\nbreak.txt',
    'del\u007F.txt',
  ];

  for (final name in traversal) {
    test('rejects ${Uri.encodeComponent(name)}', () async {
      await expectLater(
        writeFileIn(files.path, name, [1, 2, 3]),
        throwsA(
          isA<ShellException>().having(
            (e) => e.code,
            'code',
            ShellErrorCode.failed,
          ),
        ),
      );
      expect(victim.readAsStringSync(), 'safe');
      expect(root.listSync().map((e) => p.basename(e.path)), [
        'victim.txt',
      ]);
    });
  }

  test('rejects names over 255 characters', () {
    expect(() => validateFileName('a' * 256), throwsA(isA<ShellException>()));
    expect(() => validateFileName('a' * 255), returnsNormally);
  });

  test('writes valid names inside the directory', () async {
    for (final name in [
      'report.pdf',
      'photo 1 (copy).JPG',
      '..hidden..txt',
      'تقرير.pdf',
      '.env',
    ]) {
      final file = await writeFileIn(files.path, name, [7, 8]);
      expect(p.dirname(file.path), p.normalize(files.absolute.path));
      expect(p.basename(file.path), name);
      expect(file.readAsBytesSync(), [7, 8]);
    }
    expect(victim.readAsStringSync(), 'safe');
  });
}

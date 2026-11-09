import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:super_app_manager/src/cli/cli.dart';
import 'package:super_app_manager/src/cli/pack_mini.dart';

void main() {
  test('readPubspecVersion strips build number', () {
    expect(readPubspecVersion('name: x\nversion: 1.4.0+2\n'), '1.4.0-2');
    expect(readPubspecVersion('version: 0.1.0\n'), '0.1.0');
    expect(readPubspecVersion('name: x\n'), isNull);
  });

  test('defaultBundleVersion appends git sha when present', () {
    expect(
      defaultBundleVersion(pubspecVersion: '1.0.0', gitShortSha: 'abc123'),
      '1.0.0-abc123',
    );
    expect(
      defaultBundleVersion(pubspecVersion: null, gitShortSha: null),
      '0.0.0',
    );
  });

  test('parsePackMini reads positionals, flags, and env', () {
    final parsed = parsePackMini(
      ['apps/events', 'out', '--bundle-version', '1.4.0', '--', '--wasm'],
      cwd: '/repo',
      env: {'BUILD_ARGS': '--no-tree-shake-icons'},
    );
    expect(parsed.miniAppDir, p.normalize('/repo/apps/events'));
    expect(parsed.outDir, p.normalize('/repo/out'));
    expect(parsed.bundleVersion, '1.4.0');
    expect(parsed.buildArgs, ['--no-tree-shake-icons', '--wasm']);
    expect(parsed.servePort, isNull);
  });

  test('parsePackMini --serve and SERVE env', () {
    expect(
      parsePackMini(['--serve'], cwd: '/', env: const {}).servePort,
      8099,
    );
    expect(
      parsePackMini(const [], cwd: '/', env: const {'SERVE': '9000'}).servePort,
      9000,
    );
  });

  test('unknown command and help', () async {
    final lines = <String>[];
    expect(
      await SuperAppManagerCli.run(const [], writeln: lines.add),
      64,
    );
    expect(
      await SuperAppManagerCli.run(const ['help'], writeln: lines.add),
      0,
    );
    expect(
      await SuperAppManagerCli.run(const ['nope'], writeln: lines.add),
      64,
    );
  });

  test('zipWebBuild puts index.html at the archive root', () async {
    final dir = await Directory.systemTemp.createTemp('packmini');
    addTearDown(() => dir.delete(recursive: true));
    File(p.join(dir.path, 'index.html')).writeAsStringSync('<html></html>');
    File(p.join(dir.path, '.hidden')).writeAsStringSync('nope');
    Directory(p.join(dir.path, 'assets')).createSync();
    File(p.join(dir.path, 'assets', 'main.js')).writeAsStringSync('js');

    final bytes = zipWebBuild(dir);
    final archive = ZipDecoder().decodeBytes(bytes);
    final names = archive.map((f) => f.name).toList()..sort();
    expect(names, ['assets/main.js', 'index.html']);
  });

  test('packmini CLI zips a fake web build without flutter', () async {
    final root = await Directory.systemTemp.createTemp('packmini-cli');
    addTearDown(() => root.delete(recursive: true));
    final mini = Directory(p.join(root.path, 'events'))..createSync();
    File(p.join(mini.path, 'pubspec.yaml')).writeAsStringSync(
      'name: events\nversion: 1.4.0\n',
    );
    Directory(p.join(mini.path, 'build', 'web')).createSync(recursive: true);
    File(
      p.join(mini.path, 'build', 'web', 'index.html'),
    ).writeAsStringSync('<html></html>');

    final lines = <String>[];
    final code = await SuperAppManagerCli.run(
      [
        'packmini',
        mini.path,
        p.join(root.path, 'out'),
        '--bundle-version',
        '1.4.0',
      ],
      writeln: lines.add,
      pack: (args) => packMini(
        miniAppDir: Directory(args.miniAppDir),
        outDir: Directory(args.outDir),
        bundleVersion: args.bundleVersion,
        skipBuild: true,
      ),
    );
    expect(code, 0);
    expect(
      File(p.join(root.path, 'out', 'events-1.4.0.zip')).existsSync(),
      isTrue,
    );
    expect(lines.join('\n'), contains('"version": "1.4.0"'));
    expect(lines.join('\n'), contains('SHA-256:'));
  });
}

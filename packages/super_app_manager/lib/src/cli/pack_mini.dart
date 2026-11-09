import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// How to run `flutter build web`. Tests inject a fake.
typedef ProcessRunner =
    Future<int> Function(List<String> command, String workingDirectory);

class PackMiniResult {
  const PackMiniResult({
    required this.zip,
    required this.sha256,
    required this.version,
    required this.name,
  });

  final File zip;
  final String sha256;
  final String version;
  final String name;

  String catalogJson({String url = 'https://<cdn>/'}) {
    final fileName = p.basename(zip.path);
    final href = url.endsWith('/') ? '$url$fileName' : '$url/$fileName';
    return '"offline": {"url": "$href", "version": "$version", '
        '"sha256": "$sha256"}';
  }

  String get devDefines =>
      '--dart-define=DEV_MINI_APP_BUNDLE_URL=http://localhost:8099/'
      '${p.basename(zip.path)} \\\n'
      '  --dart-define=DEV_MINI_APP_BUNDLE_VERSION=$version \\\n'
      '  --dart-define=DEV_MINI_APP_BUNDLE_SHA256=$sha256';
}

/// Reads `version:` from a Flutter pubspec. `1.0.0+1` becomes `1.0.0-1`.
String? readPubspecVersion(String pubspec) {
  final match = RegExp(
    r'^version:\s*(\S+)',
    multiLine: true,
  ).firstMatch(pubspec);
  final raw = match?.group(1)?.trim();
  if (raw == null || raw.isEmpty) return null;
  return raw.replaceAll('+', '-');
}

String defaultBundleVersion({
  required String? pubspecVersion,
  String? gitShortSha,
}) {
  final base = (pubspecVersion == null || pubspecVersion.isEmpty)
      ? '0.0.0'
      : pubspecVersion;
  if (gitShortSha == null || gitShortSha.isEmpty) return base;
  return '$base-$gitShortSha';
}

/// Zips [webDir] with `index.html` at the archive root. Hidden files are
/// skipped so the zip matches `zip -qrX … -x '.*'`.
Uint8List zipWebBuild(Directory webDir) {
  final archive = Archive();
  final root = p.normalize(webDir.path);
  final files =
      webDir
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  for (final file in files) {
    final relative = p.posix.joinAll(
      p.split(p.relative(file.path, from: root)),
    );
    if (relative.split('/').any((s) => s.startsWith('.'))) continue;
    final bytes = file.readAsBytesSync();
    archive.add(ArchiveFile(relative, bytes.length, bytes));
  }
  if (archive.isEmpty) {
    throw StateError('No files to zip in ${webDir.path}');
  }
  return Uint8List.fromList(ZipEncoder().encodeBytes(archive));
}

Future<String?> gitShortSha(String dir) async {
  try {
    final result = await Process.run('git', [
      '-C',
      dir,
      'rev-parse',
      '--short',
      'HEAD',
    ]);
    if (result.exitCode != 0) return null;
    final sha = (result.stdout as String).trim();
    return sha.isEmpty ? null : sha;
  } catch (_) {
    return null;
  }
}

Future<int> runFlutterBuild({
  required String workingDirectory,
  required List<String> extraArgs,
  ProcessRunner? runner,
}) {
  final command = <String>[
    'flutter',
    'build',
    'web',
    '--release',
    '--no-web-resources-cdn',
    '--base-href',
    '/',
    '--no-source-maps',
    ...extraArgs,
  ];
  final run =
      runner ??
      (cmd, cwd) async {
        final process = await Process.start(
          cmd.first,
          cmd.skip(1).toList(),
          workingDirectory: cwd,
          runInShell: true,
        );
        await Future.wait([
          stdout.addStream(process.stdout),
          stderr.addStream(process.stderr),
        ]);
        return process.exitCode;
      };
  return run(command, workingDirectory);
}

Future<PackMiniResult> packMini({
  required Directory miniAppDir,
  required Directory outDir,
  String? bundleVersion,
  List<String> buildArgs = const [],
  bool skipBuild = false,
  ProcessRunner? runner,
  Future<String?> Function(String dir)? resolveGitSha,
}) async {
  if (!miniAppDir.existsSync()) {
    throw FileSystemException('Mini app directory not found', miniAppDir.path);
  }
  final pubspec = File(p.join(miniAppDir.path, 'pubspec.yaml'));
  if (!pubspec.existsSync()) {
    throw FileSystemException('No pubspec.yaml in', miniAppDir.path);
  }

  final version =
      bundleVersion ??
      defaultBundleVersion(
        pubspecVersion: readPubspecVersion(pubspec.readAsStringSync()),
        gitShortSha: await (resolveGitSha ?? gitShortSha)(miniAppDir.path),
      );
  final name = p.basename(miniAppDir.path);

  if (!skipBuild) {
    stdout.writeln('Building $name $version');
    final code = await runFlutterBuild(
      workingDirectory: miniAppDir.path,
      extraArgs: buildArgs,
      runner: runner,
    );
    if (code != 0) {
      throw ProcessException('flutter', [
        'build',
        'web',
      ], 'flutter build web exited $code');
    }
  }

  final webDir = Directory(p.join(miniAppDir.path, 'build', 'web'));
  if (!webDir.existsSync()) {
    throw FileSystemException(
      'Missing build/web — pack after a web build',
      webDir.path,
    );
  }

  outDir.createSync(recursive: true);
  final zip = File(p.join(outDir.path, '$name-$version.zip'));
  if (zip.existsSync()) zip.deleteSync();
  final bytes = zipWebBuild(webDir);
  zip.writeAsBytesSync(bytes);
  return PackMiniResult(
    zip: zip,
    sha256: sha256.convert(bytes).toString(),
    version: version,
    name: name,
  );
}

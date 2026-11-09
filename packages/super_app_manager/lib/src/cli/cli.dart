import 'dart:io';

import 'package:path/path.dart' as p;

import 'pack_mini.dart';

const usage = '''
Usage: dart run super_app_manager <command>

Commands:
  packmini   Build a Flutter web mini app into an offline zip
  help       Show this message

packmini [mini_app_dir] [out_dir]
  --bundle-version <v>   default: pubspec version + git short sha
  --serve [port]         serve out_dir afterwards (default 8099)
  --                     extra `flutter build web` flags

Env (same as the old bash script): VERSION, BUILD_ARGS, SERVE.

Example (from any project that depends on this package):
  dart run super_app_manager packmini path/to/mini_app
''';

class PackMiniArgs {
  const PackMiniArgs({
    required this.miniAppDir,
    required this.outDir,
    this.bundleVersion,
    this.buildArgs = const [],
    this.servePort,
  });

  final String miniAppDir;
  final String outDir;
  final String? bundleVersion;
  final List<String> buildArgs;
  final int? servePort;
}

class ArgParseException implements Exception {
  const ArgParseException(this.message);
  final String message;
  @override
  String toString() => message;
}

List<String> splitBuildArgs(String? raw) {
  if (raw == null) return const [];
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return const [];
  return trimmed.split(RegExp(r'\s+'));
}

PackMiniArgs parsePackMini(
  List<String> args, {
  String? cwd,
  Map<String, String>? env,
}) {
  final environment = env ?? Platform.environment;
  final root = cwd ?? Directory.current.path;
  var bundleVersion = environment['VERSION'];
  if (bundleVersion != null && bundleVersion.isEmpty) bundleVersion = null;
  final buildArgs = [...splitBuildArgs(environment['BUILD_ARGS'])];
  int? servePort;
  final serveEnv = environment['SERVE'];
  if (serveEnv != null && serveEnv.isNotEmpty) {
    servePort = int.tryParse(serveEnv) ?? 8099;
  }

  final positionals = <String>[];
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--') {
      buildArgs.addAll(args.sublist(i + 1));
      break;
    }
    if (arg == '-h' || arg == '--help') {
      throw const ArgParseException(usage);
    }
    if (arg == '--serve') {
      if (i + 1 < args.length && int.tryParse(args[i + 1]) != null) {
        servePort = int.parse(args[++i]);
      } else {
        servePort = 8099;
      }
      continue;
    }
    if (arg.startsWith('--serve=')) {
      servePort = int.tryParse(arg.substring('--serve='.length)) ?? 8099;
      continue;
    }
    if (arg == '--bundle-version' || arg == '--version') {
      if (i + 1 >= args.length) {
        throw const ArgParseException('Missing value for --bundle-version');
      }
      bundleVersion = args[++i];
      continue;
    }
    if (arg.startsWith('--bundle-version=')) {
      bundleVersion = arg.substring('--bundle-version='.length);
      continue;
    }
    if (arg.startsWith('--version=')) {
      bundleVersion = arg.substring('--version='.length);
      continue;
    }
    if (arg.startsWith('-')) {
      throw ArgParseException('Unknown option: $arg\n\n$usage');
    }
    positionals.add(arg);
  }
  if (positionals.length > 2) {
    throw ArgParseException(
      'Too many arguments: ${positionals.join(' ')}\n\n$usage',
    );
  }

  final mini = positionals.isNotEmpty ? positionals[0] : root;
  final out = positionals.length > 1
      ? positionals[1]
      : p.join(root, 'build', 'mini_app_bundles');
  return PackMiniArgs(
    miniAppDir: p.normalize(p.isAbsolute(mini) ? mini : p.join(root, mini)),
    outDir: p.normalize(p.isAbsolute(out) ? out : p.join(root, out)),
    bundleVersion: bundleVersion,
    buildArgs: buildArgs,
    servePort: servePort,
  );
}

abstract final class SuperAppManagerCli {
  static Future<int> run(
    List<String> args, {
    String? cwd,
    Map<String, String>? env,
    Future<PackMiniResult> Function(PackMiniArgs args)? pack,
    Future<void> Function(Directory dir, int port)? serve,
    void Function(String message)? writeln,
  }) async {
    final log = writeln ?? stdout.writeln;
    if (args.isEmpty ||
        args.first == 'help' ||
        args.first == '-h' ||
        args.first == '--help') {
      log(usage.trimRight());
      return args.isEmpty ? 64 : 0;
    }

    final command = args.first;
    if (command != 'packmini' && command != 'pack-mini' && command != 'pack') {
      log('Unknown command "$command".\n\n$usage'.trimRight());
      return 64;
    }

    late final PackMiniArgs parsed;
    try {
      parsed = parsePackMini(args.skip(1).toList(), cwd: cwd, env: env);
    } on ArgParseException catch (e) {
      stderr.writeln(e.message.trimRight());
      return 64;
    }

    try {
      final packFn =
          pack ??
          (PackMiniArgs a) => packMini(
            miniAppDir: Directory(a.miniAppDir),
            outDir: Directory(a.outDir),
            bundleVersion: a.bundleVersion,
            buildArgs: a.buildArgs,
          );
      final result = await packFn(parsed);
      final size = _sizeLabel(result.zip.lengthSync());
      log('');
      log('Bundle: ${result.zip.path} ($size)');
      log('SHA-256: ${result.sha256}');
      log('');
      log('Catalog entry (host it over https):');
      log('  ${result.catalogJson()}');
      log('');
      log('Dev host:');
      log('  ${result.devDefines}');
      final port = parsed.servePort;
      if (port != null) {
        final serveFn = serve ?? serveDirectory;
        await serveFn(Directory(parsed.outDir), port);
      }
      return 0;
    } catch (e) {
      stderr.writeln(e);
      return 1;
    }
  }
}

String _sizeLabel(int bytes) {
  if (bytes < 1024) return '${bytes}B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(0)}K';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}M';
}

Future<void> serveDirectory(Directory dir, int port) async {
  final root = p.normalize(dir.path);
  final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  stdout.writeln(
    '\nServing $root on http://localhost:$port (Ctrl+C to stop)',
  );
  await for (final request in server) {
    try {
      final relative = Uri.decodeComponent(
        request.uri.path == '/' ? '' : request.uri.path.substring(1),
      );
      final full = p.normalize(p.join(root, relative));
      if (!p.isWithin(root, full) && full != root) {
        request.response
          ..statusCode = HttpStatus.forbidden
          ..close();
        continue;
      }
      final file = File(full);
      if (!file.existsSync()) {
        request.response
          ..statusCode = HttpStatus.notFound
          ..write('Not found')
          ..close();
        continue;
      }
      request.response.headers.contentType = ContentType.binary;
      await request.response.addStream(file.openRead());
      await request.response.close();
    } catch (_) {
      request.response
        ..statusCode = HttpStatus.internalServerError
        ..close();
    }
  }
}

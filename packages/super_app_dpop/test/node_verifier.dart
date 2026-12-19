// Checks proofs with the Node test Gudea server's own DPoP code
// (tool/test_backends/gudea_auth_server/src/dpop.js), so the app and the
// server agree. Needs Node 20+ and `npm install` in that folder.
import 'dart:convert';
import 'dart:io';

final _serverDir = Directory('../../tool/test_backends/gudea_auth_server');

Future<String> _node(String script, Object input) async {
  if (!Directory('${_serverDir.path}/node_modules').existsSync()) {
    final r = await Process.run('npm', [
      'install',
      '--silent',
    ], workingDirectory: _serverDir.path);
    if (r.exitCode != 0) throw StateError('npm install: ${r.stderr}');
  }
  final p = await Process.start('node', [
    '--input-type=module',
    '-e',
    script,
  ], workingDirectory: _serverDir.path);
  p.stdin.write(jsonEncode(input));
  await p.stdin.close();
  final out = await p.stdout.transform(utf8.decoder).join();
  final err = await p.stderr.transform(utf8.decoder).join();
  if (await p.exitCode != 0) throw StateError(err.trim());
  return out.trim();
}

const _readInput = '''
let raw = '';
for await (const chunk of process.stdin) raw += chunk;
const input = JSON.parse(raw);
''';

/// The server's check; returns the key thumbprint or throws.
Future<String> verifyDpopProof(
  String proof, {
  required String htm,
  required String htu,
  String? accessToken,
}) => _node(
  '''
import { verifyDpopProof } from './src/dpop.js';
$_readInput
const jkt = await verifyDpopProof(input.proof, {
  method: input.htm, url: input.htu, seenJtis: new Map(),
  accessToken: input.accessToken ?? undefined,
});
console.log(jkt);
''',
  {'proof': proof, 'htm': htm, 'htu': htu, 'accessToken': accessToken},
);

/// RFC 7638 thumbprint, computed by jose in Node.
Future<String> jwkThumbprint(Map<String, String> jwk) => _node(
  '''
import { calculateJwkThumbprint } from 'jose';
$_readInput
console.log(await calculateJwkThumbprint(input, 'sha256'));
''',
  jwk,
);

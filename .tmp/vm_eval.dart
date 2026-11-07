import 'dart:convert';
import 'dart:io';

/// Tiny VM-service client: dart run .tmp/vm_eval.dart <wsUri> <isolateId> <targetId> <expression>
void main(List<String> args) async {
  if (args.length < 4) {
    stderr.writeln('usage: vm_eval.dart wsUri isolateId targetId expression');
    exit(2);
  }
  final ws = await WebSocket.connect(args[0]);
  var nextId = 1;
  Future<Object?> call(String method, Map<String, Object?> params) async {
    final id = nextId++;
    ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params}));
    await for (final raw in ws) {
      final msg = jsonDecode(raw as String) as Map<String, dynamic>;
      if (msg['id'] != id) continue;
      if (msg['error'] != null) {
        throw StateError(jsonEncode(msg['error']));
      }
      return msg['result'];
    }
    throw StateError('no response');
  }

  final result = await call('evaluate', {
    'isolateId': args[1],
    'targetId': args[2],
    'expression': args[3],
    'disableBreakpoints': true,
  });
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
  await ws.close();
}

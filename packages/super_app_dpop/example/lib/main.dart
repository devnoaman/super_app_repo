import 'package:flutter/material.dart';
import 'package:super_app_dpop/super_app_dpop.dart';

void main() => runApp(const MaterialApp(home: KeyDemo()));

/// Creates the device key and shows a proof, to check the native side on a
/// real phone.
class KeyDemo extends StatefulWidget {
  const KeyDemo({super.key});
  @override
  State<KeyDemo> createState() => _KeyDemoState();
}

class _KeyDemoState extends State<KeyDemo> {
  String _out = '';

  Future<void> _run() async {
    try {
      final key = await DeviceDpopKey.load() ?? await DeviceDpopKey.create();
      final proof = await DpopProofs(key).proof(
        'POST',
        Uri.parse('https://uat.gudea.gov.iq/api/v1/auth/login'),
      );
      setState(() => _out =
          'level: ${key.securityLevel}\njkt: ${dpopThumbprint(key)}\n\n$proof');
    } on DeviceKeyException catch (e) {
      setState(() => _out = '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('super_app_dpop')),
    floatingActionButton: FloatingActionButton(
      onPressed: _run,
      child: const Icon(Icons.key),
    ),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: SelectableText(_out),
    ),
  );
}

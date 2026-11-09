import 'dart:io';

import 'package:super_app_manager/src/cli/cli.dart';

Future<void> main(List<String> args) async {
  exit(await SuperAppManagerCli.run(args));
}

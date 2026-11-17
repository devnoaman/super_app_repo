/// Keeps a mini app's `web/routes.json` equal to its [MiniLinks]. For tests
/// and tools only: it uses `dart:io`, so never import it from app code.
library;

import 'dart:io';

import 'src/mini_links.dart';

export 'src/mini_links.dart';

/// Writes [links] to [path] (relative to the app's folder) when the file is
/// missing or different, and then throws, so the run that found it stale
/// fails: locally you commit the rewritten file and run again, and CI
/// refuses a commit that forgot it.
///
/// Call it from a test, which runs in the app's folder:
///
/// ```dart
/// test('web/routes.json matches the links', () => syncMiniLinksFile(links));
/// ```
void syncMiniLinksFile(MiniLinks links, {String path = 'web/routes.json'}) {
  final file = File(path);
  final wanted = links.encode();
  if (file.existsSync() && file.readAsStringSync() == wanted) return;
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(wanted);
  throw StateError(
    '$path was out of date and has been rewritten from the app\'s links. '
    'Commit it and run again.',
  );
}

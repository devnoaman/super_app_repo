import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:super_app_forms/super_app_forms.dart';

import '../offline/super_app_connectivity.dart';
import 'form_library_storage.dart';

/// The answer to a [FormLibraryFetcher] call.
sealed class FormLibraryFetch {
  const FormLibraryFetch();

  /// The library for the requested mini apps.
  const factory FormLibraryFetch.updated(FormLibrary library) =
      FormLibraryUpdated;

  /// Nothing changed since the revision the host sent.
  const factory FormLibraryFetch.unchanged() = FormLibraryUnchanged;
}

class FormLibraryUpdated extends FormLibraryFetch {
  const FormLibraryUpdated(this.library);
  final FormLibrary library;
}

class FormLibraryUnchanged extends FormLibraryFetch {
  const FormLibraryUnchanged();
}

/// Downloads the form templates of [miniAppIds] and every variable from the
/// host's backend. [revision] is the one the host already has, or null; a
/// backend that sees no change since it returns
/// [FormLibraryFetch.unchanged]. Throw on failure; the host keeps what it
/// has.
///
/// The response body is the [FormLibrary] JSON shape.
typedef FormLibraryFetcher =
    Future<FormLibraryFetch> Function({
      required List<String> miniAppIds,
      String? revision,
    });

/// Printable forms on the host: keeps the templates and variables of the
/// mini apps the user can open, so `shell.printForm` works offline.
///
/// ```dart
/// // main()
/// SuperAppForms.fetcher = ({required miniAppIds, revision}) async {
///   final response = await api.get('/forms/library', query: {
///     'miniAppIds': miniAppIds.join(','),
///     if (revision != null) 'revision': revision,
///   });
///   if (response.statusCode == 304) return const FormLibraryFetch.unchanged();
///   return FormLibraryFetch.updated(FormLibrary.fromJson(response.data));
/// };
///
/// // whenever the catalog is loaded
/// unawaited(SuperAppForms.sync(catalog.map((app) => app.id)));
/// ```
///
/// Templates are the same for every user of the host, so they are kept
/// across sign-out. Call [clear] to drop them.
abstract final class SuperAppForms {
  /// How the host downloads its forms. Without one, [sync] does nothing and
  /// only templates already stored can print.
  static FormLibraryFetcher? fetcher;
  static FormLibraryStorage storage = FileFormLibraryStorage();

  static FormLibrary? _library;
  static Future<bool>? _syncing;
  static final _changes = StreamController<FormLibrary>.broadcast();

  /// The library after each sync that changed it.
  static Stream<FormLibrary> get changes => _changes.stream;

  /// What is stored now. Empty before the first sync.
  static Future<FormLibrary> library() async =>
      _library ??= await storage.read() ?? FormLibrary.empty;

  /// Downloads the forms of [miniAppIds] — every mini app this user can
  /// open — when the device is online. The stored set becomes exactly these
  /// apps: templates of apps no longer listed are dropped. Returns whether
  /// anything changed. Never throws. Syncs run one after another.
  static Future<bool> sync(Iterable<String> miniAppIds) =>
      _enqueue(_ids(miniAppIds), partial: false);

  static List<String> _ids(Iterable<String> miniAppIds) => {
    for (final id in miniAppIds)
      if (id.isNotEmpty) id,
  }.toList()..sort();

  static Future<bool> _enqueue(List<String> ids, {required bool partial}) {
    final previous = _syncing ?? Future<bool>.value(false);
    late final Future<bool> next;
    next = previous
        .catchError((Object _) => false)
        .then((_) => _syncOnce(ids, partial: partial))
        .whenComplete(() {
          if (identical(_syncing, next)) _syncing = null;
        });
    return _syncing = next;
  }

  static Future<bool> _syncOnce(List<String> ids, {required bool partial}) async {
    final fetch = fetcher;
    if (fetch == null || ids.isEmpty) return false;
    try {
      if (!await SuperAppConnectivity.check()) return false;
    } catch (_) {
      // Unknown: try anyway.
    }
    try {
      final current = await library();
      final sameSet = !partial && listEquals(current.miniAppIds, ids);
      final answer = await fetch(
        miniAppIds: ids,
        revision: sameSet && current.revision.isNotEmpty
            ? current.revision
            : null,
      );
      switch (answer) {
        case FormLibraryUnchanged():
          return false;
        case FormLibraryUpdated(:final library):
          final fetched = library.copyWith(
            miniAppIds: ids,
            syncedAt: DateTime.now(),
          );
          // A full sync replaces the set. A partial one (a single app,
          // fetched on demand) adds to it, and its revision only describes
          // that app: drop it so the next full sync asks for everything.
          final stored = partial
              ? current.merge(fetched).copyWith(revision: '')
              : fetched;
          await storage.write(stored);
          _library = stored;
          _changes.add(stored);
          return true;
      }
    } catch (error) {
      debugPrint('[super_app_forms] sync failed: $error');
      return false;
    }
  }

  /// Template [key] of [miniAppId]. When that mini app was never synced
  /// (opened before the first catalog sync finished), fetches it once if
  /// online and looks again. A synced app without the key gets null: the form
  /// is not published, and the next full sync brings it once it is.
  static Future<FormTemplate?> template(String miniAppId, String key) async {
    final current = await library();
    final stored = current.template(miniAppId, key);
    if (stored != null || current.miniAppIds.contains(miniAppId)) return stored;
    await _enqueue([miniAppId], partial: true);
    return (await library()).template(miniAppId, key);
  }

  /// Drops every stored template and variable.
  static Future<void> clear() async {
    _library = null;
    await storage.clear();
  }

  @visibleForTesting
  static void resetForTest() {
    _library = null;
    _syncing = null;
    fetcher = null;
    storage = MemoryFormLibraryStorage();
  }
}

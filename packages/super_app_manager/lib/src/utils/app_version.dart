import '../mini_app_entity/mini_app_entity.dart';

/// Compares dotted version strings (`1.4.0`, `0.0.0-dev`). Non-numeric
/// pieces are ignored, missing segments count as `0`.
int compareAppVersions(String a, String b) {
  List<int> parts(String version) => [
    for (final piece in version.split(RegExp(r'[^0-9]+')))
      if (piece.isNotEmpty) int.parse(piece),
  ];
  final left = parts(a);
  final right = parts(b);
  final n = left.length > right.length ? left.length : right.length;
  for (var i = 0; i < n; i++) {
    final da = i < left.length ? left[i] : 0;
    final db = i < right.length ? right[i] : 0;
    if (da != db) return da.compareTo(db);
  }
  return 0;
}

extension MiniAppEntityVersion on MiniAppEntity {
  /// Whether [version] is at least [requiredVersion]. Empty required
  /// versions always pass.
  bool get meetsRequiredVersion {
    final required = requiredVersion.trim();
    if (required.isEmpty) return true;
    return compareAppVersions(version, required) >= 0;
  }
}

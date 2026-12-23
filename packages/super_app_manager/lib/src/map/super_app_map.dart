import 'package:super_app_common/super_app_common.dart';

import '../host/super_app_host.dart';

/// Map settings for the built-in location picker. Set them in `main()`.
///
/// The default tiles come from OpenStreetMap's own server. It is run by
/// volunteers, needs an app to identify itself with [userAgent] and may block
/// heavy use, so give a published app its own provider or server here.
/// https://operations.osmfoundation.org/policies/tiles/
abstract final class SuperAppMap {
  /// `{z}`, `{x}` and `{y}` are filled in per tile. A provider's key in here
  /// ships inside the app: restrict it to your app id at the provider.
  static String tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Identifies this app to the tile server. Null uses [SuperAppHost.id].
  /// OpenStreetMap blocks generic ids such as `com.example.app`.
  static String? userAgent;

  /// Shown on the map, as the data's licence requires.
  static String attribution = '© OpenStreetMap contributors';
  static Uri attributionUrl = Uri.parse(
    'https://www.openstreetmap.org/copyright',
  );

  /// Where the map starts until the user's position is known.
  static GeoPoint initialCenter = const GeoPoint(33.3152, 44.3661); // Baghdad
}

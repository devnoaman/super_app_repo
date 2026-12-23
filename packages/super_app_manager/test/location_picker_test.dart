import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iconsax/iconsax.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_app_common/super_app_common.dart';
import 'package:super_app_manager/src/components/get_current_location.dart';
import 'package:super_app_manager/super_app_manager.dart';

class _BlankTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(TileProvider.transparentImage);
}

void main() {
  // No position in tests: the picker must still work.
  testWidgets('shows OpenStreetMap with its credit and returns the centre', (
    tester,
  ) async {
    SuperAppMap.userAgent = 'io.github.devnoaman.tests';
    addTearDown(() => SuperAppMap.userAgent = null);
    GeoPoint? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await Navigator.of(context)
                .push<GeoPoint>(
                  MaterialPageRoute(
                    builder: (_) =>
                        GetCurrentLocation(tileProvider: _BlankTiles()),
                  ),
                ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final tiles = tester.widget<TileLayer>(find.byType(TileLayer));
    expect(tiles.urlTemplate, SuperAppMap.tileUrl);
    expect(find.text(SuperAppMap.attribution), findsOneWidget);

    await tester.tap(find.byIcon(Iconsax.location));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      picked?.latitude,
      closeTo(SuperAppMap.initialCenter.latitude, 0.001),
    );
    expect(
      picked?.longitude,
      closeTo(SuperAppMap.initialCenter.longitude, 0.001),
    );
  });
}

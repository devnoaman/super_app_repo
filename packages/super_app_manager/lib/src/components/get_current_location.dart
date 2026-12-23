import 'dart:async';
import 'dart:developer';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart'
    hide NumDurationExtensions;
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:iconsax/iconsax.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:lottie/lottie.dart' hide Marker;
import 'package:geolocator/geolocator.dart' as geolocator;
import 'package:super_app_common/super_app_common.dart' show GeoPoint;
import 'package:super_app_manager/src/host/super_app_host.dart';
import 'package:super_app_manager/src/l10n/super_app_manager_strings.dart';
import 'package:super_app_manager/src/map/super_app_map.dart';
import 'package:super_app_manager/src/utils/extentions.dart';
import 'package:url_launcher/url_launcher.dart';

/// Lets the user move an OpenStreetMap map under a pin. Pops a [GeoPoint],
/// or null when closed. Settings: [SuperAppMap].
class GetCurrentLocation extends StatefulWidget {
  const GetCurrentLocation({super.key, this.tileProvider});

  /// Replaced in tests, which have no network.
  final TileProvider? tileProvider;

  @override
  State<GetCurrentLocation> createState() => _GetCurrentLocationState();
}

class _GetCurrentLocationState extends State<GetCurrentLocation>
    with SingleTickerProviderStateMixin {
  final _map = MapController();
  final _mapReady = Completer<void>();
  late final _panel = AnimationController(
    vsync: this,
    duration: Durations.extralong4,
  );
  Timer? _settled;
  var _center = LatLng(
    SuperAppMap.initialCenter.latitude,
    SuperAppMap.initialCenter.longitude,
  );

  @override
  void initState() {
    super.initState();
    _showPosition();
    _showPanelSoon();
  }

  @override
  void dispose() {
    _settled?.cancel();
    _panel.dispose();
    _map.dispose();
    super.dispose();
  }

  /// Without the user's position the map stays where it is, and the user
  /// moves it.
  Future<void> _showPosition() async {
    try {
      final position = await _getCurrentLocation();
      await _mapReady.future;
      if (!mounted) return;
      _map.move(LatLng(position.latitude, position.longitude), 15);
    } catch (error) {
      log('No position: $error');
    }
  }

  void _showPanelSoon() {
    _settled?.cancel();
    _settled = Timer(Durations.long4, _panel.forward);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      extendBody: true,
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(4.0),
          child: FloatingActionButton(
            elevation: 0,
            onPressed: () {
              Navigator.pop(context);
            },
            shape: const CircleBorder(),
            child: const Icon(Icons.arrow_back),
          ),
        ),
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 12,
              maxZoom: 19,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onMapReady: _mapReady.complete,
              onPositionChanged: (camera, _) {
                _center = camera.center;
                _panel.reverse();
                _showPanelSoon();
              },
            ),
            children: [
              TileLayer(
                urlTemplate: SuperAppMap.tileUrl,
                tileProvider: widget.tileProvider,
                userAgentPackageName:
                    SuperAppMap.userAgent ?? SuperAppHost.id ?? 'unknown',
              ),
            ],
          ),
          PositionedDirectional(
            end: 8,
            top: MediaQuery.paddingOf(context).top + 8,
            child: const _Attribution(),
          ),
          Positioned(
            bottom: 24,
            left: 0,
            right: 0,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child:
                  Align(
                        alignment: Alignment.bottomCenter,
                        child: Material(
                          clipBehavior: Clip.hardEdge,
                          surfaceTintColor: Colors.transparent,
                          color: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: SizedBox(
                            height: 150,
                            width: context.width,
                            // color: Colors.white,
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.samStrings.selectThisLocation,
                                    style: context.textTheme.bodyLarge!
                                        .copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: context.theme.primaryColor,
                                        ),
                                  ),
                                  const Spacer(),
                                  RawMaterialButton(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    fillColor: Theme.of(context).primaryColor,
                                    onPressed: () {
                                      Navigator.pop(
                                        context,
                                        GeoPoint(
                                          _center.latitude,
                                          _center.longitude,
                                        ),
                                      );
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.all(16.0),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Iconsax.location,
                                            color: Colors.white,
                                          ),
                                          8.wGap,
                                          Text(
                                            context.samStrings.setLocation,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 16,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      )
                      .animate(
                        controller: _panel,
                      )
                      .slideY(
                        duration: 1000.ms,
                        begin: 200,
                        end: 0,
                      ),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Lottie.asset(
                'lib/assets/lottie/location.json',
                width: 45,
                height: 45,
                package: 'super_app_manager',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<Position> _getCurrentLocation() async {
    bool serviceEnabled;
    geolocator.LocationPermission permission;

    // Test if location services are enabled.
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      await Geolocator.openAppSettings();

      // Location services are not enabled don't continue
      // accessing the position and request users of the
      // App to enable the location services.
      return Future.error('Location services are disabled.');
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        // Permissions are denied, next time you could try
        // requesting permissions again (this is also where
        // Android's shouldShowRequestPermissionRationale
        // returned true. According to Android guidelines
        // your App should show an explanatory UI now.
        return Future.error('Location permissions are denied');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      // Permissions are denied forever, handle appropriately.
      return Future.error(
        'Location permissions are permanently denied, we cannot request permissions.',
      );
    }

    // When we reach here, permissions are granted and we can
    // continue accessing the position of the device.
    var loc = await Geolocator.getCurrentPosition();
    return loc;
  }
}

class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    child: GestureDetector(
      onTap: () => launchUrl(
        SuperAppMap.attributionUrl,
        mode: LaunchMode.externalApplication,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          SuperAppMap.attribution,
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontSize: 12, color: Colors.black87),
        ),
      ),
    ),
  );
}

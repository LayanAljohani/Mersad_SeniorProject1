import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ui.dart';

class LiveMap extends StatefulWidget {
  const LiveMap({
    super.key,
    this.latitude,
    this.longitude,
    this.points = const [],
    this.trackSegments,
    this.route = const [],
    this.locations = const [],
    this.height = 220,
    this.showControls = false,
    this.followLocation = false,
    this.numberedMarkers = false,
    this.onLocationTap,
  });
  final double? latitude, longitude;
  final List<LatLng> points;
  final List<List<LatLng>>? trackSegments;
  /// The planned route, drawn under the travelled path; the camera fits it.
  final List<LatLng> route;
  final List<Map<String, dynamic>> locations;
  final double height;
  final bool showControls, numberedMarkers, followLocation;
  final ValueChanged<Map<String, dynamic>>? onLocationTap;
  @override
  State<LiveMap> createState() => _LiveMapState();
}

class _LiveMapState extends State<LiveMap> {
  final controller = MapController();
  bool _mapReady = false;
  double? get latitude => widget.latitude;
  double? get longitude => widget.longitude;
  List<LatLng> get points => widget.points;
  List<LatLng> get route => widget.route;
  List<Map<String, dynamic>> get locations => widget.locations;
  double get height => widget.height;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(LiveMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextLatitude = latitude, nextLongitude = longitude;
    if (nextLatitude == null ||
        nextLongitude == null ||
        !nextLatitude.isFinite ||
        !nextLongitude.isFinite ||
        nextLatitude.abs() > 90 ||
        nextLongitude.abs() > 180) {
      return;
    }
    final changed =
        oldWidget.latitude != nextLatitude ||
            oldWidget.longitude != nextLongitude;
    if (changed &&
        (widget.followLocation ||
            oldWidget.latitude == null ||
            oldWidget.longitude == null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_mapReady ||
            latitude != nextLatitude ||
            longitude != nextLongitude) {
          return;
        }
        controller.move(
          LatLng(nextLatitude, nextLongitude),
          controller.camera.zoom,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Only a valid latitude/longitude pair is a *live* GPS position.
    // Historical trip points and planned routes must not impersonate it.
    final hasLiveGps = latitude != null &&
        longitude != null &&
        latitude!.isFinite &&
        longitude!.isFinite &&
        latitude!.abs() <= 90 &&
        longitude!.abs() <= 180;
    final livePoint = hasLiveGps ? LatLng(latitude!, longitude!) : null;
    final locationPoint = locations.isNotEmpty &&
            locations.first['latitude'] is num &&
            locations.first['longitude'] is num
        ? LatLng(
            (locations.first['latitude'] as num).toDouble(),
            (locations.first['longitude'] as num).toDouble(),
          )
        : null;
    final point = livePoint ?? locationPoint ??
        (points.isNotEmpty ? points.last : null);
    final fallbackCenter = point ?? (route.isNotEmpty ? route.first : null);
    final segments = widget.trackSegments ?? [points];
    final fitPoints = [...route, ...points, ?livePoint];

    // Don't show a fixed Jeddah location when the device has no GPS fix.
    if (fallbackCenter == null) {
      _mapReady = false;
      return ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: height,
          child: ColoredBox(
            color: const Color(0xFFF4F2F8),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.gps_off, size: 32, color: C.purple),
                  const SizedBox(height: 10),
                  Text(
                    'Waiting for GPS location',
                    style: TextStyle(color: C.ink, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: height,
        child: FlutterMap(
          mapController: controller,
          options: MapOptions(
            initialCenter: fallbackCenter,
            initialZoom: 15,
            onMapReady: () { if (mounted) _mapReady = true; },
            initialCameraFit: !widget.followLocation && fitPoints.length > 1
                ? CameraFit.coordinates(
                    coordinates: fitPoints,
                    padding: const EdgeInsets.all(28),
                    maxZoom: 16,
                  )
                : null,
            minZoom: 3,
            maxZoom: 19,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.mersad.mersadApp',
              maxNativeZoom: 19,
            ),
            if (route.length > 1)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: route,
                    color: const Color(0xFFAA91DD),
                    strokeWidth: 5,
                    borderColor: Colors.white,
                    borderStrokeWidth: 1.5,
                  ),
                ],
              ),
            if (route.length > 1)
              MarkerLayer(
                markers: [
                  Marker(
                    point: route.first,
                    width: 18,
                    height: 18,
                    child: Container(
                      decoration: BoxDecoration(
                        color: C.purple,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: const [
                          BoxShadow(color: Color(0x33000000), blurRadius: 4),
                        ],
                      ),
                    ),
                  ),
                  Marker(
                    point: route.last,
                    width: 18,
                    height: 18,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: C.purple, width: 4),
                      ),
                    ),
                  ),
                ],
              ),
            if (segments.any((segment) => segment.length > 1))
              PolylineLayer(
                polylines: [
                  for (final segment in segments)
                    if (segment.length > 1)
                      Polyline(
                        points: segment,
                        color: const Color(0xFF5120AE),
                        strokeWidth: 5,
                      ),
                ],
              ),
            MarkerLayer(
              markers: [
                for (final location in locations)
                  Marker(
                    point: LatLng(
                      (location['latitude'] as num).toDouble(),
                      (location['longitude'] as num).toDouble(),
                    ),
                    width: 44,
                    height: 44,
                    child: Semantics(
                      button: widget.onLocationTap != null,
                      label:
                      location['rider'] ??
                          location['name'] ??
                          'Location ${locations.indexOf(location) + 1}',
                      child: GestureDetector(
                        onTap: widget.onLocationTap == null
                            ? null
                            : () => widget.onLocationTap!(location),
                        child: Container(
                          decoration: BoxDecoration(
                            color: location['fresh'] == true
                                ? C.green
                                : C.orange,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                          ),
                          alignment: Alignment.center,
                          child: widget.numberedMarkers
                              ? Text(
                            '${locations.indexOf(location) + 1}',
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                              : const Icon(
                            Icons.two_wheeler,
                            color: Colors.white,
                            size: 23,
                          ),
                        ),
                      ),
                    ),
                  ),
                // This navigation marker must represent a real GPS fix,
                // never a stored sample or planned-route coordinate.
                if (locations.isEmpty && livePoint != null)
                  Marker(
                    point: livePoint,
                    width: 44,
                    height: 44,
                    child: Container(
                      decoration: BoxDecoration(
                        color: C.purple,
                        border: Border.all(color: Colors.white, width: 4),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.navigation,
                        color: Colors.white,
                        size: 23,
                      ),
                    ),
                  ),
              ],
            ),
            if (widget.showControls)
              Positioned(
                right: 10,
                top: 10,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1F1F1A33),
                        blurRadius: 10,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                  // A Material so the buttons' ink has a surface to draw on.
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final item in [
                        (Icons.add_rounded, 'Zoom in', 1.0),
                        (Icons.remove_rounded, 'Zoom out', -1.0),
                        (
                          Icons.my_location_rounded,
                          widget.followLocation && livePoint != null
                              ? 'My location'
                              : fitPoints.length > 1 ? 'Show whole route' : 'Reset map',
                          0.0,
                        ),
                      ])
                        Semantics(
                          button: true,
                          label: item.$2,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              if (item.$3 != 0) {
                                controller.move(
                                  controller.camera.center,
                                  (controller.camera.zoom + item.$3).clamp(
                                    3.0,
                                    19.0,
                                  ),
                                );
                              } else if (widget.followLocation && livePoint != null) {
                                controller.move(livePoint, 15);
                              } else if (fitPoints.length > 1) {
                                controller.fitCamera(
                                  CameraFit.coordinates(
                                    coordinates: fitPoints,
                                    padding: const EdgeInsets.all(28),
                                    maxZoom: 16,
                                  ),
                                );
                              } else {
                                controller.move(
                                  fallbackCenter,
                                  15,
                                );
                              }
                            },
                            child: SizedBox(
                              width: 38,
                              height: 38,
                              child: Icon(item.$1, size: 22, color: C.ink),
                            ),
                          ),
                        ),
                    ],
                  ),
                  ),
                ),
              ),
            if (widget.followLocation && !hasLiveGps)
              Positioned(
                left: 10,
                top: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text('Waiting for live GPS',
                    style: TextStyle(color: C.ink, fontSize: 12)),
                ),
              ),
            if (route.length > 1 && widget.trackSegments != null)
              Positioned(
                left: 8,
                bottom: 18,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .92),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('━ Planned route', style: TextStyle(color: Color(0xFF8065BE), fontSize: 10)),
                        Text('━ Actual route', style: TextStyle(color: Color(0xFF5120AE), fontSize: 10)),
                      ],
                    ),
                  ),
                ),
              ),
            Align(
              alignment: Alignment.bottomRight,
              child: ColoredBox(
                color: Colors.white.withValues(alpha: .85),
                child: Semantics(
                  link: true,
                  label: 'OpenStreetMap copyright',
                  child: GestureDetector(
                    onTap: () => launchUrl(
                      Uri.parse('https://www.openstreetmap.org/copyright'),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Text(
                        '© OpenStreetMap contributors',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 8,
                          color: Color(0xFF6B6485),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

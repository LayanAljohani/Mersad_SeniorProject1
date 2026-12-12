// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../rider/rider_page.dart';

extension _RiderTripDetailsParts on _RiderPageState {
  Map<String, String?> _featureTripValues() {
    final t = trip;
    if (s.previewMode) return {};
    return {
      'HungerStation': t?.company ?? '—',
      'H': t == null ? '—' : initials(t.company).substring(0, 1),
      'Trip ID: HS-T0582': t == null
          ? 'Trip ID: —'
          : 'Trip ID: ${shortId(t.id)}',
      'Al-Rawdah': t?.pickup ?? '—',
      'Al-Hamra': t?.destination ?? '—',
      'New': t?.complete == true
          ? 'Completed'
          : t?.status == 'active'
          ? 'Monitoring'
          : 'New',
      '6.3 km': t?.estimatedDistanceM == null
          ? '—' : '${(t!.estimatedDistanceM! / 1000).toStringAsFixed(1)} km',
      '12 min': t?.estimatedDurationS == null
          ? '—' : '${(t!.estimatedDurationS! / 60).ceil()} min',
    };
  }

  Widget _featureDetails() {
    final t = trip;
    final live = !s.previewMode && t != null;
    final colour = live ? companyColor(t.company) : null;
    return RiderScene(
    scene: 'trip-details',
    values: {
      ...tripValues(),
      if (live) ...{'H': null, 'New': null},
    },
    hiddenLayers: s.previewMode ? {} : {'Route preview'},
    hiddenElements: live ? const {'Vector_10'} : const {},
    // Company name stops before the status pill.
    textWidths: const {'HungerStation': 160},
    paintOverrides: live ? {'Vector_9': colour!} : const {},
    overlays: s.previewMode
        ? []
        : [
            liveMap(const Rect.fromLTWH(22, 472, 346, 208), planned: true),
            if (live) ...[
              circleLetter(60, 160, 22, initials(t.company).substring(0, 1),
                  19.8, letterColor(colour!)),
              statusPill(t),
            ],
          ],
    actions: [
      back(),
      // Tapping the map opens the full-screen map, which has its own Start Trip.
      action('Open full map', 22, 472, 346, 208, () => go('route')),
      action('Start Trip', 22, 702, 346, 56, () => run(start)),
    ],
  );
  }

  Widget _featureRoute() => RiderScene(
    scene: 'route',
    values: tripValues(),
    hiddenLayers: s.previewMode
        ? {}
        : {'Map', 'Vector_24', 'Vector_25', 'Destination pin'},
    overlays: s.previewMode
        ? []
        : [liveMap(const Rect.fromLTWH(22, 116, 346, 462), planned: true)],
    actions: [back(), action('Start Trip', 22, 708, 346, 58, () => run(start))],
  );
}

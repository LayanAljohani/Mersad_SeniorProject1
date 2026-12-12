// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../rider/rider_page.dart';

extension _RiderActiveTripParts on _RiderPageState {
  Widget _featureProgress() {
    final t = trip;
    final values = tripValues();
    final live = !s.previewMode && t != null;
    final colour = live ? companyColor(t.company) : null;
    final limit = t?.speedLimitKph;
    // The status card and End Trip move down to give the map more room.
    final shift = s.previewMode ? 0.0 : 48.0;
    if (!s.previewMode) {
      values.addAll({
        // Drawn below as overlays so they fit the app font.
        '47': null,
        'km/h': null,
        '60': null,
        'Monitoring': null,
        if (live) 'H': null,
        '3.1 km': t == null ? '—' : '${t.distance.toStringAsFixed(1)} km',
        '00:06:42': duration(tripDuration(t)),
        'Connected': s.gpsFixed ? s.gpsSourceLabel : 'Waiting',
        'Connected_2': s.demoDevice != null ||
                s.telemetryAvailable && s.deviceStatus?['imu_connected'] == true
            ? 'Connected'
            : 'Disconnected',
        'Sending…': s.serverAvailable ? 'Sending…' : 'Offline',
      });
    }
    return RiderScene(
      scene: 'trip-in-progress',
      layerOffsets: {'Device status': shift, 'End Trip button': shift},
      textColors: s.previewMode
          ? const {}
          : {
        'Connected': s.gpsFixed
            ? const Color(0xFF15904D)
            : const Color(0xFF9A94AE),
        'Connected_2': s.demoDevice != null ||
            s.gateway.bleConnected &&
                s.telemetryAvailable &&
                s.deviceStatus?['imu_connected'] == true
            ? const Color(0xFF15904D)
            : const Color(0xFF9A94AE),
        'Sending…': s.serverAvailable
            ? const Color(0xFF2F6FE0)
            : const Color(0xFF9A94AE),
      },
      // Company name stops before the Monitoring pill.
      textWidths: const {'HungerStation': 160},
      // The Monitoring pill is redrawn below; with no speed limit the sign
      // is hidden instead of showing a dash.
      hiddenElements: s.previewMode
          ? const {}
          : {
              'Vector_10',
              'Vector_11',
              'Vector_12',
              if (limit == null) ...{'Vector_17', 'Vector_18'},
            },
      paintOverrides: s.previewMode
          ? const {}
          : {
        if (live) 'Vector_9': colour!,
        'Vector_41': s.gpsFixed
            ? const Color(0xFF15904D)
            : const Color(0xFF9A94AE),
        'Vector_44': s.demoDevice != null ||
            s.gateway.bleConnected &&
                s.telemetryAvailable &&
                s.deviceStatus?['imu_connected'] == true
            ? const Color(0xFF15904D)
            : const Color(0xFF9A94AE),
        'Vector_47': s.serverAvailable
            ? const Color(0xFF2F6FE0)
            : const Color(0xFF9A94AE),
      },
      values: values,
      hiddenLayers: s.previewMode
          ? {}
          : {'Live map', 'Vector_34', 'Rider marker'},
      overlays: s.previewMode
          ? []
          : [
              liveMap(Rect.fromLTWH(22, 384, 346, 130 + shift),
                  showRoute: true, controls: true),
              if (live)
                circleLetter(58, 150, 19, initials(t.company).substring(0, 1),
                    17.1, letterColor(colour!)),
              // Monitoring pill: same place as the design, sized to its text.
              Positioned(
                right: 390 - 356,
                top: 137,
                height: 28,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDDF3E6),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF15904D),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'Monitoring',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                          height: 1,
                          color: Color(0xFF15904D),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Current speed with km/h right after the number.
              baselineText(
                40,
                315.7,
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      s.speedKph?.toStringAsFixed(0) ?? '—',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                        fontSize: 68,
                        height: 1,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'km/h',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                        height: 1,
                        color: Color(0xFFE4D8FF),
                      ),
                    ),
                  ],
                ),
              ),
              if (limit != null)
                circleLetter(312, 268, 30, limit.toStringAsFixed(0), 25,
                    const Color(0xFF1F1A33)),
            ],
      actions: [
        back(),
        action('End Trip', 22, 700 + shift, 346, 58, () => run(finish)),
      ],
    );
  }
}

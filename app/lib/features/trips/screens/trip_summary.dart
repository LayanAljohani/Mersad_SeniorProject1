// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../rider/rider_page.dart';

extension _RiderSummaryParts on _RiderPageState {
  Widget _featureSummary() {
    final t = trip, values = tripValues(), hidden = <String>{};
    final hiddenElements = <String>{};
    // Stats and events move down to give the map more room; less room
    // when both event rows are shown.
    var shift = 0.0, noEvents = false;
    final paints = <String, Color>{};
    final justEnded =
        GoRouterState.of(context).uri.queryParameters['ended'] == '1';
    final overlay = <Widget>[];
    if (!s.previewMode) {
      final d = tripDuration(t), rows = s.tripDetail['samples'] as List? ?? [];
      final speeds = <double>[];
      var validPositions = 0;
      for (final row in rows) {
        if (row['fix_ok'] != 1 && row['fix_ok'] != true) continue;
        validPositions++;
        final speed = row['speed_mps'];
        if (speed is num && speed.isFinite && speed >= 0) {
          speeds.add(speed.toDouble());
        }
      }
      final mean = speeds.isEmpty
          ? null
          : speeds.reduce((a, b) => a + b) / speeds.length * 3.6;
      final groups = <String, int>{};
      for (final e in s.tripDetail['events'] as List? ?? []) {
        final kind = e['kind']?.toString() ?? 'Motion event';
        groups[kind] = (groups[kind] ?? 0) + 1;
      }
      final entries = groups.entries.toList();
      values.addAll({
        'Tue, 14 Jan 2026 · 10:24 AM – 10:42 AM': fmtDate(
          s.tripDetail['started_at'],
        ),
        '6.3 km': validPositions > 0 && t != null
            ? '${t.distance.toStringAsFixed(1)} km'
            : '—',
        '18 min': d == null ? '—' : '${d.inMinutes} min',
        '21 km/h': mean == null ? '—' : '${mean.toStringAsFixed(0)} km/h',
      });
      for (var i = 0; i < 2; i++) {
        if (i >= entries.length) {
          hidden.add(['Event Harsh Braking', 'Event Speeding'][i]);
          continue;
        }
        values[['Harsh Braking', 'Speeding'][i]] = entries[i].key;
        final count = entries[i].value;
        values[['1 event', '1 event_2'][i]] =
        '$count ${count == 1 ? 'event' : 'events'}';
      }
      hidden.addAll({'Route map', 'Vector_27', 'Vector_28', 'Group_7'});
      if (t != null) {
        // Company circle in the company's own colour (same as Home).
        final colour = companyColor(t.company);
        values['H'] = null;
        hiddenElements.add('Vector_9');
        overlay.add(companyBadge(58, 150, 19,
            initials(t.company).substring(0, 1), 17.1, colour,
            letterColor(colour)));
        // Company name in a normal size, on up to two lines, stopping
        // before the "Completed" pill.
        values['HungerStation'] = null;
        overlay.add(Positioned(
          left: 90,
          top: 128,
          width: 152,
          height: 44,
          child: IgnorePointer(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                t.company,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  color: Color(0xFF1F1A33),
                ),
              ),
            ),
          ),
        ));
      }
      shift = entries.length >= 2 ? 56 : 86;
      noEvents = entries.isEmpty;
      overlay.add(liveMap(Rect.fromLTWH(22, 230, 346, 124 + shift),
          showRoute: true, controls: true));
      if (noEvents) {
        overlay.add(Positioned(
          left: 22,
          top: 502 + shift,
          child: const Text(
            'No events detected on this trip.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              height: 1.3,
              color: Color(0xFF6B6485),
            ),
          ),
        ));
      }
    }
    return RiderScene(
      scene: 'trip-summary',
      paintOverrides: paints,
      hiddenElements: hiddenElements,
      layerOffsets: {
        for (final id in [
          'Stat Distance',
          'Stat Duration',
          'Stat Avg. Speed',
          'Detected Events',
          'Event Harsh Braking',
          'Event Speeding',
        ])
          id: shift,
      },
      values: values,
      hiddenLayers: hidden,
      overlays: overlay,
      actions: [
        back(),
        action('Done', 22, 700, 346, 58, () => go(justEnded ? 'dashboard' : 'home')),
      ],
    );
  }
}

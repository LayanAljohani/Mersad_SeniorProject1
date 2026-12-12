// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../rider/rider_page.dart';

extension _RiderDashboardParts on _RiderPageState {
  Widget _featureDashboard() {
    final values = <String, String?>{},
        hidden = <String>{},
        elements = <String>{};
    final overlays = <Widget>[];
    // Extra page height for the risky event rows under the artwork.
    var extra = 0.0;
    if (!s.previewMode) {
      final now = DateTime.now(),
          day = DateTime(
            DateTime.now().year,
            DateTime.now().month,
            DateTime.now().day,
          );
      // Riders can work all 7 days. The week runs Sunday to Saturday, as in
      // Saudi Arabia, and the target is the 10h daily limit on each day.
      const dailyLimit = 10;
      final weekStart = day.subtract(Duration(days: now.weekday % 7));
      final today = now.weekday % 7; // 0 = Sunday
      final worked = workedBetween(weekStart, now),
          target = const Duration(hours: 7 * dailyLimit);
      final remainder = target - worked;
      // This week's risky events: the card count and the rows below use the
      // same list, so their numbers always match.
      final weekEvents = s.events.where((e) {
        final at =
        DateTime.tryParse(e['captured_at']?.toString() ?? '')?.toLocal();
        return at != null && !at.isBefore(weekStart);
      }).toList();
      final fraction = (worked.inSeconds / target.inSeconds).clamp(0.0, 1.0);
      values.addAll({
        'of 40h assigned': 'of ${target.inHours}h assigned',
        '66%': '${(fraction * 100).round()}%',
        '26h 30m': duration(worked, hours: true),
        '13h 30m remaining':
        '${duration(remainder.isNegative ? Duration.zero : remainder, hours: true)} remaining',
        '92': '—',
        // Trips actually ridden this week (completed or in progress); a
        // planned trip that has not started yet does not count.
        '21':
        '${s.trips.where((t) {
          final at = tripTime(t);
          return tripStatus(t) != 'Planned' &&
              at != null &&
              !at.isBefore(weekStart);
        }).length}',
        '4': '${weekEvents.length}',
      });
      // Day labels follow the Sunday-first week, centred under each bar.
      const days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
      for (final d in days) {
        values[d] = null;
      }
      for (var i = 0; i < 7; i++) {
        overlays.add(
          Positioned(
            left: 59 + 42.0 * i - 20,
            top: 469,
            width: 40,
            height: 14,
            child: IgnorePointer(
              child: Text(
                days[i],
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                  height: 1,
                  color: Color(0xFF7D7799),
                ),
              ),
            ),
          ),
        );
      }
      hidden.addAll({'Event Harsh braking', 'Event Speeding'});
      elements.add('Vector_13');
      for (var i = 18; i <= 24; i++) {
        elements.add('Vector_$i');
      }
      // Recent risky events: one row per event type with its count, like
      // Detected Events on Trip Summary. Tapping a row opens Risky Events
      // filtered to that type.
      final groups = riskGroups(weekEvents);
      // Starts right under the "Recent risky events" title (y≈613).
      const rowTop = 640.0, rowHeight = 60.0, gap = 10.0;
      if (groups.isEmpty) {
        overlays.add(
          const Positioned(
            left: 22,
            top: rowTop,
            width: 346,
            child: IgnorePointer(
              child: Text(
                'No risky events this week.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  height: 1.3,
                  color: Color(0xFF6B6485),
                ),
              ),
            ),
          ),
        );
      }
      for (var i = 0; i < groups.length; i++) {
        final kind = groups[i].key;
        overlays.add(
          Positioned(
            left: 22,
            top: rowTop + i * (rowHeight + gap),
            width: 346,
            height: rowHeight,
            child: riskTypeRow(
              kind,
              groups[i].value,
              onTap: () => go(
                // Opens on this week, the same period as these rows.
                'risky-events?period=week&type=${Uri.encodeQueryComponent(kind)}',
              ),
            ),
          ),
        );
      }
      extra = math.max(
        0.0,
        rowTop + groups.length * (rowHeight + gap) + 16 - 760,
      );
      overlays.add(
        Positioned(
          left: 50,
          top: 170,
          width: 112,
          height: 112,
          child: CustomPaint(painter: _WorkingHoursPainter(fraction: fraction)),
        ),
      );
      overlays.add(
        Positioned(
          left: 40,
          top: 374,
          width: 310,
          height: 88,
          child: CustomPaint(
            painter: _WorkingHoursPainter(
              hours: [
                for (var i = 0; i < 7; i++)
                  workedBetween(
                    weekStart.add(Duration(days: i)),
                    weekStart.add(Duration(days: i + 1)),
                  ).inSeconds /
                      3600,
              ],
              today: today,
            ),
          ),
        ),
      );
    }
    return RiderScene(
      scene: 'dashboard',
      values: values,
      hiddenLayers: hidden,
      hiddenElements: elements,
      overlays: overlays,
      extraHeight: extra,
      actions: [
        ...navigation(dashboard: true),
        action(
          'Notifications',
          320,
          58,
          48,
          48,
              () => toast(
            context,
            s.events.isEmpty
                ? 'No notifications'
                : '${s.events.length} recorded events',
          ),
        ),
        // See All opens every risky event (it used to open the trips).
        // The tap area now sits on the "See All" text (y≈613); the old one
        // was under it, so tapping the text did nothing.
        action('See All', 290, 590, 100, 46, () => go('risky-events')),
      ],
    );
  }
}

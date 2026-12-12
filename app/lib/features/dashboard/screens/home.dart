// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../rider/rider_page.dart';

/// A filled circle in the company's colour with its letter centred, drawn
/// on top of the artwork circle (centre cx, cy and radius r in artwork
/// points). The artwork circles kept their sample colours, so the same
/// company showed up in different colours.
Widget companyBadge(double cx, double cy, double r, String letter,
    double size, Color colour, Color letterColour, {double ring = 0}) =>
    Positioned(
      left: cx - r - ring,
      top: cy - r - ring,
      width: 2 * (r + ring),
      height: 2 * (r + ring),
      child: IgnorePointer(
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colour,
            shape: BoxShape.circle,
            border: ring > 0
                ? Border.all(color: Colors.white, width: ring)
                : null,
          ),
          child: Text(
            letter,
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
              fontSize: size,
              height: 1,
              color: letterColour,
            ),
          ),
        ),
      ),
    );

extension _RiderHomeParts on _RiderPageState {
  Widget _featureHome() {
    // Every trip (in progress, planned, completed); the first three are shown.
    final trips = sortedTrips(s.trips);
    final values = <String, String?>{'of 8h today': 'of 10h today'};
    final hidden = <String>{};
    final hiddenElements = <String>{};
    final paints = <String, Color>{};
    final letters = <Widget>[];
    final widths = <String, double>{};
    // Linked companies without repeats; also decides how many company
    // circles show at the top.
    final names = companyNames();
    final actions = <SceneAction>[
      ...navigation(),
      action(
        'Notifications',
        318,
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
      action('See All', 312, 478, 64, 44, () => seeAllTrips()),
    ];
    if (!s.previewMode) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final worked = workedBetween(today, now);
      final completedToday = s.trips.where((t) {
        final at = tripTime(t);
        return t.complete && at != null && !at.isBefore(today);
      }).length;
      values.addAll({
        'Good morning': DateTime.now().hour < 12
            ? 'Good morning'
            : 'Good afternoon',
        'Ahmed': s.riderName.split(' ').first,
        'Ahmed Al-Harbi': s.riderName,
        // Drawn centred by circleLetter below.
        'AH': null,
        // TODO: add the motorcycle ID (MC-…) once riders have one.
        'Delivery Rider · MC-0412': 'Delivery Rider',
        'Verified': 'Pending',
        'RD-20418': riderId,
        '3': '$completedToday',
        '5h 40m': duration(worked, hours: true),
        '2': '${s.events.length}',
        '(3)': '(${trips.length})',
      });
      for (var i = 0; i < 3; i++) {
        final layer = ['Trip HungerStation', 'Trip Jahez', 'Trip Keeta'][i];
        if (i >= trips.length) {
          hidden.add(layer);
          continue;
        }
        final t = trips[i];
        widths[['HungerStation', 'Jahez', 'Keeta'][i]] = 138;
        letters.add(statusPill(t,
            right: 390 - 312, top: 545 + 76.0 * i, height: 20, fontSize: 10.5));
        values[['HungerStation', 'Jahez', 'Keeta'][i]] = t.company;
        values[[
          'Al-Rawdah → Al-Hamra',
          'Al-Balad → Al-Safa',
          'Al-Naseem → Al-Rawdah',
        ][i]] =
        '${t.pickup} → ${t.destination}';
        // Same company = same colour: the circle is drawn here in the
        // company's colour, not left to the artwork.
        values[['H_2', 'J_2', 'K_2'][i]] = null;
        final colour = companyColor(t.company);
        hiddenElements.add(['Vector_59', 'Vector_63', 'Vector_67'][i]);
        letters.add(companyBadge(58, 564 + 76.0 * i, 19,
            initials(t.company).substring(0, 1), 17.1, colour,
            letterColor(colour)));
      }
      for (var i = 0; i < 3; i++) {
        values[['H', 'J', 'K'][i]] = null;
        if (i >= names.length) continue;
        final colour = companyColor(names[i]);
        hiddenElements.add(['Vector_48', 'Vector_49', 'Vector_50'][i]);
        letters.add(companyBadge(186 + 26.0 * i, 286, 14,
            initials(names[i]).substring(0, 1), 13, colour,
            letterColor(colour), ring: 1.5));
      }
      if (s.avatarBase64 == null) {
        letters.add(circleLetter(70, 204, 27, initials(s.riderName), 22,
            const Color(0xFF6D2BD9)));
      }
    }
    for (var i = 0; i < (s.previewMode ? 3 : trips.length.clamp(0, 3)); i++) {
      final t = s.previewMode ? s.trips[i] : trips[i];
      actions.add(
        action(
          t.company,
          22,
          530 + i * 76,
          346,
          68,
              () => run(() => openTrip(t)),
        ),
      );
    }
    if (!s.previewMode) {
      hiddenElements.add('Vector_44');
      hiddenElements.add('Vector_56');
      if (s.events.isEmpty) hiddenElements.add('Vector_35');
      // Only as many circles as there are different companies (the same
      // company linked twice used to leave empty circles).
      for (var i = names.length; i < 3; i++) {
        hiddenElements.add(['Vector_48', 'Vector_49', 'Vector_50'][i]);
      }
    }
    return RiderScene(
      scene: 'home',
      overlays: s.previewMode
          ? const []
          : [
        ...letters,
        ?avatar(const Rect.fromLTWH(43, 177, 54, 54), s.avatarBase64),
        // Empty track drawn over the artwork's sample progress (which was
        // always about 3/4 full), then the real progress on top.
        Positioned(
          left: 154,
          top: 441.5,
          width: 82,
          height: 6,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFFE6E0F5),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
        Positioned(
          left: 155,
          top: 442,
          width:
          80 *
              (workedBetween(
                DateTime(
                  DateTime.now().year,
                  DateTime.now().month,
                  DateTime.now().day,
                ),
                DateTime.now(),
              ).inSeconds /
                  (10 * 3600))
                  .clamp(0.0, 1.0),
          height: 5,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFF6D2BD9),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      ],
      hiddenElements: hiddenElements,
      // The rider's full name shrinks to fit instead of being cut with "…".
      fitTexts: const {'Ahmed Al-Harbi'},
      // Trip names and routes stop before the ">" button (starts at x≈318).
      textWidths: {
        'Ahmed Al-Harbi': 234,
        'Delivery Rider · MC-0412': 234,
        'RD-20418': 120,
        'Ahmed': 292,
        'HungerStation': 222,
        'Jahez': 222,
        'Keeta': 222,
        'Al-Rawdah → Al-Hamra': 222,
        'Al-Balad → Al-Safa': 222,
        'Al-Naseem → Al-Rawdah': 222,
        // Company names stop before the status pill.
        ...widths,
      },
      paintOverrides: paints,
      textColors: s.previewMode
          ? const {}
          : const {'Verified': Color(0xFFD9CCF7)},
      values: values,
      hiddenLayers: hidden,
      actions: actions,
    );
  }
}

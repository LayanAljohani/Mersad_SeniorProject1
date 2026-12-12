// Risky Events: every risky event of the rider, by type and one by one.
// Opened from "See All" (and the type rows) under "Recent risky events" on
// the Dashboard.
part of '../../rider/rider_page.dart';

const _riskInk = Color(0xFF1F1A33);
const _riskMuted = Color(0xFF7D7799);
const _riskPurple = Color(0xFF6D2BD9);

/// The event's type as the server names it (e.g. "Harsh Braking").
String eventKind(Map e) => e['kind']?.toString() ?? 'Motion event';

/// Icon, colour and light background for an event type. Shared by the
/// Dashboard rows and this screen, so a type looks the same everywhere.
(IconData, Color, Color) riskStyle(String kind) {
  final k = kind.toLowerCase();
  if (k.contains('accel')) {
    return (
    Icons.warning_amber_rounded,
    const Color(0xFFE5384F),
    const Color(0xFFFDE4E7),
    );
  }
  if (k.contains('brak')) {
    return (Icons.info_outline, _riskPurple, const Color(0xFFEFE8FC));
  }
  if (k.contains('speed')) {
    return (Icons.speed, const Color(0xFFD97706), const Color(0xFFFFF1DC));
  }
  if (k.contains('route') || k.contains('deviat')) {
    return (Icons.alt_route, const Color(0xFF2563EB), const Color(0xFFE3ECFD));
  }
  if (k.contains('turn') || k.contains('corner') || k.contains('swerv')) {
    return (
    Icons.turn_sharp_right,
    const Color(0xFF0E9F8E),
    const Color(0xFFDDF5F1),
    );
  }
  return (Icons.report_gmailerrorred, _riskPurple, const Color(0xFFEFE8FC));
}

/// Every event type with how many times it happened, most first.
List<MapEntry<String, int>> riskGroups(Iterable<Map<String, dynamic>> events) {
  final counts = <String, int>{};
  for (final e in events) {
    final kind = eventKind(e);
    counts[kind] = (counts[kind] ?? 0) + 1;
  }
  return counts.entries.toList()
    ..sort((a, b) => b.value != a.value
        ? b.value.compareTo(a.value)
        : a.key.compareTo(b.key));
}

/// One type row: icon, type name and an "N events" pill, the same look as
/// Detected Events on Trip Summary.
Widget riskTypeRow(String kind, int count, {VoidCallback? onTap}) {
  final (icon, fg, bg) = riskStyle(kind);
  return Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              child: Icon(icon, color: fg, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                kind,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  color: _riskInk,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$count ${count == 1 ? 'event' : 'events'}',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

extension _RiderRiskyEventsParts on _RiderPageState {
  Widget _featureRiskyEvents() {
    // A type row on the Dashboard opens this screen already filtered.
    final params = GoRouterState.of(context).uri.queryParameters;
    final query = params['type'];
    // Period: a type row on the Dashboard opens on "This week" (the same
    // numbers as the Dashboard); See All opens on "All time".
    final period = eventPeriod ?? (params['period'] == 'week' ? 'week' : 'all');
    final now = DateTime.now();
    final weekStart = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday % 7));
    final events = period == 'all'
        ? s.events
        : s.events.where((e) {
      final at = DateTime.tryParse(e['captured_at']?.toString() ?? '')
          ?.toLocal();
      return at != null && !at.isBefore(weekStart);
    }).toList();
    final groups = riskGroups(events);
    final kinds = [for (final g in groups) g.key];
    var filter = eventFilter ?? query ?? 'All';
    if (filter != 'All' && !kinds.contains(filter)) filter = 'All';

    DateTime at(Map e) =>
        DateTime.tryParse(e['captured_at']?.toString() ?? '') ?? DateTime(0);
    final list = events
        .where((e) => filter == 'All' || eventKind(e) == filter)
        .toList()
      ..sort((a, b) => at(b).compareTo(at(a)));
    final tripsById = {for (final t in s.trips) t.id: t};

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                child: Row(
                  children: [
                    Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => go('dashboard'),
                        child: const SizedBox(
                          width: 48,
                          height: 48,
                          child: Icon(
                            Icons.chevron_left,
                            size: 28,
                            color: _riskInk,
                            semanticLabel: 'Back',
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'Risky Events',
                        textAlign: TextAlign.center,
                        style: tripText(20, FontWeight.w700, _riskInk),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // This week / All time switch.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECE6FA),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      for (final (value, label) in const [
                        ('week', 'This week'),
                        ('all', 'All time'),
                      ])
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            // A chosen type with no events in the new period
                            // falls back to All by itself.
                            onTap: () =>
                                _applyViewUpdate(() => eventPeriod = value),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: period == value
                                    ? Colors.white
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(11),
                                boxShadow: period == value
                                    ? const [
                                  BoxShadow(
                                    color: Color(0x146D2BD9),
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ]
                                    : null,
                              ),
                              child: Text(
                                label,
                                style: tripText(
                                  14,
                                  FontWeight.w700,
                                  period == value ? _riskPurple : _riskMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // Type filter: All, then every type that happened.
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  children: [
                    for (final name in ['All', ...kinds])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: tripChip(
                          name == 'All' ? 'All (${events.length})' : name,
                          filter == name,
                              () => _applyViewUpdate(() => eventFilter = name),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: events.isEmpty
                    ? Center(
                  child: Text(
                    period == 'week'
                        ? 'No risky events this week.'
                        : 'No risky events recorded yet.',
                    style: tripText(14, FontWeight.w500, _riskMuted),
                  ),
                )
                    : ListView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    22,
                    0,
                    22,
                    24 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    if (filter == 'All') ...[
                      Text(
                        'By type',
                        style: tripText(
                          13.5,
                          FontWeight.w700,
                          _riskMuted,
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (final g in groups)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: SizedBox(
                            height: 60,
                            child: riskTypeRow(
                              g.key,
                              g.value,
                              onTap: () => _applyViewUpdate(
                                    () => eventFilter = g.key,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                    ],
                    Text(
                      filter == 'All'
                          ? 'All events (${list.length})'
                          : '$filter (${list.length})',
                      style: tripText(13.5, FontWeight.w700, _riskMuted),
                    ),
                    const SizedBox(height: 10),
                    for (final e in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _eventCard(
                          e,
                          tripsById[e['trip_id']?.toString()],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One event: type, date and time, and the trip it happened on. Tapping
  /// it opens that trip.
  Widget _eventCard(Map<String, dynamic> e, DeliveryTrip? t) {
    final kind = eventKind(e);
    final (icon, fg, bg) = riskStyle(kind);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: t == null ? null : () => run(() => openTrip(t)),
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                child: Icon(icon, color: fg, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tripText(15, FontWeight.w700, _riskInk),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      fmtDate(e['captured_at']),
                      style: tripText(12.5, FontWeight.w400, _riskMuted),
                    ),
                    if (t != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${t.company} · ${t.pickup} → ${t.destination}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tripText(12.5, FontWeight.w400, _riskMuted),
                      ),
                    ],
                  ],
                ),
              ),
              if (t != null)
                const Icon(Icons.chevron_right, color: _riskPurple),
            ],
          ),
        ),
      ),
    );
  }
}

// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../rider/rider_page.dart';

extension _RiderTripHistoryParts on _RiderPageState {
  void _featureSeeAllTrips() {
    s.companyFilter = 'All';
    statusFilter = 'All';
    go('my-trips');
  }

  DateTime? _featureTripTime(DeliveryTrip t) {
    final j = t.toJson();
    return DateTime.tryParse(
      (j['completed_at'] ?? j['started_at'] ?? j['created_at'])?.toString() ??
          '',
    )?.toLocal();
  }

  String _featureTripSection(DeliveryTrip t) {
    final date = tripTime(t);
    if (date == null) return 'This Week';
    final now = DateTime.now();
    // The week starts on Sunday (as on the Dashboard), not Monday, so a
    // Sunday trip is "This Week" here too.
    final start = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday % 7));
    if (!date.isBefore(start)) return 'This Week';
    if (!date.isBefore(start.subtract(const Duration(days: 7)))) {
      return 'Last Week';
    }
    return '${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][date.month - 1]} ${date.year}';
  }

  String _featureTripStatus(DeliveryTrip t) => t.complete
      ? 'Completed'
      : t.status == 'active'
      ? 'In progress'
      : 'Planned';

  List<String> _featureTripCompanies() => {
    ...companyNames(),
    for (final t in s.trips) t.company,
  }.toList();

  String _featureLiveTripSection(DeliveryTrip t) => switch (tripStatus(t)) {
    'In progress' => 'In progress',
    'Planned' => 'Upcoming',
    _ => tripSection(t),
  };

  List<DeliveryTrip> _featureSortedTrips(Iterable<DeliveryTrip> trips) {
    int rank(DeliveryTrip t) =>
        const {'In progress': 0, 'Planned': 1}[tripStatus(t)] ?? 2;
    return trips.toList()
      ..sort((a, b) {
        final byRank = rank(a).compareTo(rank(b));
        if (byRank != 0) return byRank;
        return (tripTime(b) ?? DateTime(1970))
            .compareTo(tripTime(a) ?? DateTime(1970));
      });
  }

  Widget _featureLiveTrips() {
    final companies = tripCompanies();
    if (s.companyFilter != 'All' && !companies.contains(s.companyFilter)) {
      s.companyFilter = 'All';
    }
    final filtered = sortedTrips(s.trips
        .where((t) => s.companyFilter == 'All' || t.company == s.companyFilter)
        .where((t) => statusFilter == 'All' || tripStatus(t) == statusFilter));
    return RiderScene(
      scene: 'my-trips',
      hiddenLayers: const {
        'Chip All',
        'Chip HungerStation',
        'Chip Jahez',
        'Chip Keeta',
        'Trip HS-T0582',
        'Trip JZ-T0477',
        'Trip KT-T0311',
      },
      values: const {'This Week': null, 'Last Week': null},
      overlays: [
        if (statusFilter != 'All')
          Positioned(
            left: 352,
            top: 64,
            width: 9,
            height: 9,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFE8344E),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
            ),
          ),
        Positioned(
          left: 0,
          top: 116,
          width: 390,
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            children: [
              for (final name in ['All', ...companies])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: tripChip(
                    name,
                    s.companyFilter == name,
                        () => _applyViewUpdate(() => s.companyFilter = name),
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          left: 22,
          top: 170,
          width: 346,
          height: 590,
          child: filtered.isEmpty
              ? tripsEmpty()
              : ListView(
            padding: const EdgeInsets.only(bottom: 48),
            children: [
              for (var i = 0; i < filtered.length; i++) ...[
                if (i == 0 ||
                    liveTripSection(filtered[i]) !=
                        liveTripSection(filtered[i - 1]))
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 4 : 10, bottom: 10),
                    child: Text(
                      liveTripSection(filtered[i]),
                      style: tripText(13.5, FontWeight.w700, const Color(0xFF7D7799)),
                    ),
                  ),
                tripCard(filtered[i]),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ],
      actions: [
        ...navigation(),
        action('Filter', 322, 58, 46, 46, showTripFilter),
      ],
    );
  }

  Widget _featureTripCard(DeliveryTrip t) {
    final status = tripStatus(t);
    final avatar = companyColor(t.company);
    final darkText = letterColor(avatar) != Colors.white;
    final (pillBg, pillFg, pillIcon) = switch (status) {
      'Completed' => (const Color(0xFFE3F6EA), const Color(0xFF15904D), Icons.check_rounded),
      'In progress' => (const Color(0xFFFFF1DC), const Color(0xFFB45309), Icons.radio_button_checked),
      _ => (const Color(0xFFF1ECFD), const Color(0xFF6D2BD9), Icons.schedule_rounded),
    };
    // Shorter than fmtDate (no year when it's this year) so the line fits.
    final raw = t.toJson()['completed_at'] ?? t.toJson()['started_at'];
    final at = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    final when = at != null && at.year == DateTime.now().year
        ? fmtDate(raw).replaceFirst(' ${at.year}', '')
        : fmtDate(raw);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFF0ECF9)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: busy ? null : () => run(() => openTrip(t)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: avatar,
                child: Text(
                  initials(t.company).substring(0, 1),
                  style: tripText(17, FontWeight.w800,
                      darkText ? const Color(0xFF1E1B2E) : Colors.white),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            t.company,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tripText(15, FontWeight.w700, const Color(0xFF1E1B2E)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: pillBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(pillIcon, size: 12, color: pillFg),
                              const SizedBox(width: 4),
                              Text(status, style: tripText(11.5, FontWeight.w700, pillFg)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${t.pickup} → ${t.destination}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tripText(13, FontWeight.w500, const Color(0xFF4B4763)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '#${shortId(t.id)} · ${when == '—' ? (status == 'Planned' ? 'Not started yet' : '—') : when}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tripText(11.5, FontWeight.w500, const Color(0xFF9A95B0)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFFB7B2C9), size: 22),
            ],
          ),
        ),
      ),
    );
  }

  Widget _featureTripsEmpty() => Padding(
    padding: const EdgeInsets.only(top: 60),
    child: Column(
      children: [
        const Icon(Icons.route_outlined, size: 40, color: Color(0xFFB7B2C9)),
        const SizedBox(height: 12),
        Text(
          s.trips.isEmpty ? 'No trips yet' : 'No trips match this filter',
          style: tripText(15, FontWeight.w700, const Color(0xFF1E1B2E)),
        ),
        if (s.trips.isNotEmpty) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => _applyViewUpdate(() {
              s.companyFilter = 'All';
              statusFilter = 'All';
            }),
            child: Text('Clear filters',
                style: tripText(13.5, FontWeight.w700, const Color(0xFF6D2BD9))),
          ),
        ],
      ],
    ),
  );

  Future<void> _featureShowTripFilter() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6E0F5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text('Filter by status',
                  style: tripText(17, FontWeight.w700, const Color(0xFF1E1B2E))),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final status in _RiderPageState._tripStatuses)
                    tripChip(status, statusFilter == status,
                            () => Navigator.pop(context, status)),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) _applyViewUpdate(() => statusFilter = picked);
  }

  Widget _featureLiveTripRows(List<DeliveryTrip> records) => ListView(
    padding: EdgeInsets.zero,
    children: [
      for (var i = 0; i < records.length; i++) ...[
        if (i == 0 ||
            tripSection(records[i]) != tripSection(records[i - 1])) ...[
          if (i > 0) const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              tripSection(records[i]),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Color(0xFF7D7799),
                height: 18 / 14,
              ),
            ),
          ),
        ],
        SizedBox(
          height: 84 * MediaQuery.textScalerOf(context).scale(1),
          child: RiderScene(
            scene: 'my-trips',
            viewport: const Rect.fromLTWH(22, 210, 346, 84),
            visibleLayers: const {'Trip HS-T0582'},
            maxWidth: 346,
            values: {
              'H': initials(records[i].company).substring(0, 1),
              'HS-T0582': shortId(records[i].id),
              'Al-Rawdah → Al-Hamra':
              '${records[i].pickup} → ${records[i].destination}',
              'Tue, 14 Jan 2026 · 10:42 AM': fmtDate(
                records[i].toJson()['completed_at'] ??
                    records[i].toJson()['started_at'] ??
                    records[i].toJson()['created_at'],
              ),
              'Completed': records[i].complete
                  ? 'Completed'
                  : records[i].status == 'active'
                  ? 'Monitoring'
                  : 'Planned',
            },
            textWidths: const {'Al-Rawdah → Al-Hamra': 162, 'HS-T0582': 160},
            actions: [
              action(
                shortId(records[i].id),
                22,
                210,
                346,
                84,
                    () => run(() => openTrip(records[i])),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    ],
  );

  Widget _featureTrips() {
    if (!s.previewMode) return liveTrips();
    final filtered =
    s.trips
        .where(
          (t) => s.companyFilter == 'All' || t.company == s.companyFilter,
    )
        .toList()
      ..sort(
            (a, b) => (tripTime(b) ?? DateTime(1970)).compareTo(
          tripTime(a) ?? DateTime(1970),
        ),
      );
    final hidden = <String>{};
    final values = <String, String?>{};
    final actions = <SceneAction>[
      ...navigation(),
      action('Filter', 322, 58, 46, 46, () {
        s.companyFilter = 'All';
        _applyViewUpdate(() {});
      }),
    ];
    const names = ['All', 'HungerStation', 'Jahez', 'Keeta'];
    const xs = [22.0, 82.0, 206.0, 280.0];
    const widths = [52.0, 116.0, 66.0, 66.0];
    for (var i = 0; i < 4; i++) {
      actions.add(
        action(names[i], xs[i], 118, widths[i], 34, () {
          s.companyFilter = names[i];
          _applyViewUpdate(() {});
        }),
      );
    }
    if (!s.previewMode) {
      for (var i = 0; i < 3; i++) {
        final layer = ['Trip HS-T0582', 'Trip JZ-T0477', 'Trip KT-T0311'][i];
        if (i >= filtered.length) {
          hidden.add(layer);
          continue;
        }
        final t = filtered[i];
        values[['HS-T0582', 'JZ-T0477', 'KT-T0311'][i]] = shortId(t.id);
        values[[
          'Al-Rawdah → Al-Hamra',
          'Al-Balad → Al-Safa',
          'Al-Naseem → Al-Rawdah',
        ][i]] =
        '${t.pickup} → ${t.destination}';
        values[[
          'Tue, 14 Jan 2026 · 10:42 AM',
          'Tue, 14 Jan 2026 · 09:02 AM',
          'Sun, 11 Jan 2026 · 04:16 PM',
        ][i]] = fmtDate(
          t.toJson()['completed_at'] ?? t.toJson()['started_at'],
        );
        values[['Completed', 'Completed_2', 'Completed_3'][i]] = t.complete
            ? 'Completed'
            : t.status == 'active'
            ? 'Monitoring'
            : 'Planned';
        values[['H', 'J', 'K'][i]] = initials(t.company).substring(0, 1);
      }
    }
    for (var i = 0; s.previewMode && i < filtered.length.clamp(0, 3); i++) {
      actions.add(
        action(
          const ['HS-T0582', 'JZ-T0477', 'KT-T0311'][i],
          22,
          [210.0, 310.0, 460.0][i],
          346,
          84,
              () {
            final t = filtered[i];
            s.selectedTrip = DeliveryTrip(
              const ['HS-T0582', 'JZ-T0477', 'KT-T0311'][i],
              t.company,
              t.pickup,
              t.destination,
              t.distance,
              complete: true,
              status: 'completed',
            );
            go('trip-summary');
          },
        ),
      );
    }
    if (!s.previewMode) {
      hidden.addAll({'Trip HS-T0582', 'Trip JZ-T0477', 'Trip KT-T0311'});
      values['This Week'] = null;
      values['Last Week'] = null;
    }
    return RiderScene(
      scene: 'my-trips',
      paintOverrides: {
        for (var i = 0; i < names.length; i++)
          'Vector_${8 + i}': s.companyFilter == names[i]
              ? const Color(0xFF6D2BD9)
              : Colors.white,
      },
      textColors: {
        for (final name in names)
          name: s.companyFilter == name
              ? Colors.white
              : const Color(0xFF7D7799),
      },
      overlays: s.previewMode
          ? []
          : [
        Positioned(
          left: 22,
          top: 176,
          width: 346,
          height: 560,
          child: liveTripRows(filtered),
        ),
      ],
      values: values,
      hiddenLayers: hidden,
      actions: actions,
    );
  }
}

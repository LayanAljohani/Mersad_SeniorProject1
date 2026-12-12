import 'dart:ui' as ui;
import 'dart:math' as math;
import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../state/app_state.dart';
import '../../core/widgets/rider_scene.dart';
import '../profile/profile_photo.dart';
import '../../core/widgets/maps/live_map.dart';
import '../../core/ui.dart' show toast;

part '../profile/screens/profile_screens.dart';
part '../trips/trip_actions.dart';
part '../device/screens/device_screens.dart';
part '../trips/screens/trip_history.dart';
part '../dashboard/screens/home.dart';
part '../company/screens/company_screens.dart';
part '../trips/screens/trip_details.dart';
part '../trips/screens/active_trip.dart';
part '../trips/screens/trip_summary.dart';
part '../dashboard/screens/dashboard.dart';
part '../dashboard/widgets/working_hours_painter.dart';
part '../dashboard/widgets/dashboard_dock.dart';
part '../dashboard/screens/risky_events.dart';

/// Refreshes replace the active trip record; a selection can still hold its
/// initial snapshot. Prefer the current measurement for that same trip.
DeliveryTrip? displayedRiderTrip(AppState state) {
  final selected = state.selectedTrip, active = state.activeTrip;
  if (active != null && (selected == null || selected.id == active.id)) {
    return active;
  }
  return selected ?? (state.trips.isEmpty ? null : state.trips.first);
}

class RiderPage extends StatefulWidget {
  const RiderPage({super.key, required this.state, required this.screen});
  final AppState state;
  final String screen;
  @override
  State<RiderPage> createState() => _RiderPageState();
}

class _RiderPageState extends State<RiderPage> {
  void _applyViewUpdate(VoidCallback update) => setState(update);
  AppState get s => widget.state;
  Timer? tick;
  bool busy = false;
  String? avatarDraft;
  // Trips screen: status filter (the company filter lives in AppState).
  String statusFilter = 'All';
  // Risky Events screen: event type filter.
  String? eventFilter;
  // Risky Events screen: 'week' (this week, from Sunday) or 'all'.
  String? eventPeriod;
  late final TextEditingController name, phone, email;
  void go(String page) => context.go('/rider/$page');
  @override
  void initState() {
    super.initState();
    avatarDraft = s.avatarBase64;
    name = TextEditingController(text: s.riderName);
    phone = TextEditingController(
      text: s.previewMode ? '+966 5XXXXXXXX' : s.phone,
    );
    email = TextEditingController(text: s.email);
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted &&
          (s.activeTrip != null ||
              widget.screen == 'my-device' ||
              widget.screen == 'trip-in-progress')) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    name.dispose();
    phone.dispose();
    email.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) toast(context, readableError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  DeliveryTrip? get trip => displayedRiderTrip(s);
  String get riderId => s.publicRiderId ?? '—';
  String fmtDate(dynamic raw) {
    final d = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (d == null) return '—';
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '${const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1]}, ${d.day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1]} ${d.year} · ${hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  Duration? tripDuration(DeliveryTrip? t) {
    if (t == null) return null;
    final j = t.toJson();
    final start =
        DateTime.tryParse(j['started_at']?.toString() ?? '') ??
            (s.activeTrip?.id == t.id ? s.tripStarted : null);
    final end =
        DateTime.tryParse(j['completed_at']?.toString() ?? '') ??
            (s.activeTrip?.id == t.id ? DateTime.now() : null);
    return start == null || end == null ? null : end.difference(start);
  }

  String duration(Duration? d, {bool hours = false}) {
    if (d == null) return '—';
    if (hours) return '${d.inHours}h ${d.inMinutes % 60}m';
    return '${d.inHours.toString().padLeft(2, '0')}:${(d.inMinutes % 60).toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
  }

  List<SceneAction> navigation({bool dashboard = false}) {
    final pages = dashboard
        ? ['home', 'dashboard', 'my-trips', 'my-device', 'profile']
        : ['home', 'my-trips', 'my-device', 'profile'];
    final labels = dashboard
        ? ['Home', 'Dashboard', 'Trips', 'Device', 'Profile']
        : ['Home', 'Trips', 'Device', 'Profile'];
    return [
      for (var i = 0; i < pages.length; i++)
        SceneAction(
          labels[i],
          Rect.fromLTWH(i * 390 / pages.length, 760, 390 / pages.length, 84),
              () => go(pages[i]),
        ),
    ];
  }

  SceneAction action(
      String label,
      double x,
      double y,
      double w,
      double h,
      VoidCallback callback,
      ) => SceneAction(label, Rect.fromLTWH(x, y, w, h), busy ? null : callback);
  SceneAction back() => action(
    'Back',
    18,
    54,
    48,
    48,
        () => go(
      const {
        'edit-profile': 'profile',
        'my-companies': 'profile',
        'route': 'trip-details',
        'trip-summary': 'my-trips',
      }[widget.screen] ??
          'home',
    ),
  );
  Widget? avatar(Rect rect, String? raw) {
    if (s.previewMode || raw == null) return null;
    try {
      return Positioned.fromRect(
        rect: rect,
        child: ClipOval(
          child: Image.memory(
            base64Decode(raw),
            fit: BoxFit.cover,
            gaplessPlayback: true,
          ),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> choosePhoto() => _RiderProfileParts(this)._featureChoosePhoto();

  Future<void> openTrip(DeliveryTrip t) => _RiderTripActionParts(this)._featureOpenTrip(t);

  Future<void> start() => _RiderTripActionParts(this)._featureStart();

  Future<void> finish() => _RiderTripActionParts(this)._featureFinish();

  bool get deviceConnected =>
      s.previewMode ||
          s.demoDevice != null ||
          (s.gateway.supported
              ? s.gateway.bleConnected &&
              s.telemetryAvailable &&
              s.transport == 'ble'
              : s.telemetryAvailable && s.transport == 'usb');

  Future<void> unlink() => _RiderDeviceParts(this)._featureUnlink();

  Widget liveMap(Rect rect,
      {bool planned = false, bool showRoute = false, bool controls = false}) =>
      Positioned.fromRect(
        rect: rect,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: map(rect.height,
              planned: planned, showRoute: showRoute, controls: controls),
        ),
      );
  /// [planned] joins the planned route to the path (Trip Details, Route).
  /// [showRoute] draws it as its own line under the path (Trip in Progress).
  Widget map(double height,
      {bool planned = false, bool showRoute = false, bool controls = false}) {
    final points = <LatLng>[], route = <LatLng>[];
    final segments = <List<LatLng>>[];
    for (final raw in s.tripDetail['samples'] as List? ?? []) {
      final p = raw as Map;
      final action = p['track_action'];
      if (action == 'skip') continue;
      if (p['fix_ok'] != 1 && p['fix_ok'] != true) continue;
      final lat = p['latitude'], lon = p['longitude'];
      if (lat is! num || lon is! num || !lat.isFinite || !lon.isFinite ||
          lat.abs() > 90 || lon.abs() > 180) continue;
      final point = LatLng(lat.toDouble(), lon.toDouble());
      if (segments.isEmpty || action == 'start' || action == 'break') {
        segments.add(<LatLng>[]);
      }
      segments.last.add(point);
      points.add(point);
    }
    if (planned || showRoute) {
      dynamic raw =
          (s.tripDetail['trip'] as Map?)?['planned_route'] ??
              trip?.toJson()['planned_route'];
      if (raw is String) {
        try {
          raw = jsonDecode(raw);
        } catch (_) {
          raw = null;
        }
      }
      if (raw is List) {
        for (final p in raw) {
          if (p is! List || p.length < 2 || p[0] is! num || p[1] is! num) {
            continue;
          }
          final lat = (p[0] as num).toDouble(), lon = (p[1] as num).toDouble();
          if (lat.isFinite &&
              lon.isFinite &&
              lat.abs() <= 90 &&
              lon.abs() <= 180) {
            route.add(LatLng(lat, lon));
          }
        }
      }
    }

    return LiveMap(
      height: height,
      followLocation: widget.screen == 'trip-in-progress',
      latitude: widget.screen != 'trip-summary' && s.gpsFixed
          ? (s.position?['latitude'] as num?)?.toDouble()
          : null,
      longitude: widget.screen != 'trip-summary' && s.gpsFixed
          ? (s.position?['longitude'] as num?)?.toDouble()
          : null,
      points: points,
      trackSegments: segments,
      route: (planned || showRoute) ? route : const [],
      showControls: controls,
    );
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: widget.screen == 'home'
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark,
    child: AnimatedBuilder(
      animation: s,
      builder: (context, _) => Scaffold(
        backgroundColor: const Color(0xFFF6F4FB),
        resizeToAvoidBottomInset: true,
        body: const {'home', 'my-trips', 'my-device', 'profile'}
            .contains(widget.screen)
            ? LayoutBuilder(
          builder: (context, c) {
            // Same geometry as RiderScene's bottom nav (390-wide artwork,
            // 84pt bar, max 460 wide) so the button sits between
            // Trips and Device, raised above the bar.
            final scale = math.min(c.maxWidth, 460) / 390;
            final vertical = math.max(
              1.0,
              MediaQuery.textScalerOf(context).scale(1),
            );
            final navHeight =
            math.min(c.maxHeight * .4, 84 * scale * vertical);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(child: screen()),
                Positioned(
                  left: (c.maxWidth - DashboardDock.width * scale) / 2,
                  bottom: navHeight - DashboardDock.below * scale,
                  width: DashboardDock.width * scale,
                  height: DashboardDock.height * scale,
                  child: DashboardDock(onTap: () => go('dashboard')),
                ),
              ],
            );
          },
        )
            : screen(),
      ),
    ),
  );
  Widget screen() => switch (widget.screen) {
    'home' => home(),
    'my-device' => device(),
    'profile' => profile(),
    'edit-profile' => editProfile(),
    'my-companies' => companies(),
    'my-trips' => trips(),
    'trip-details' => details(),
    'route' => route(),
    'trip-in-progress' => progress(),
    'trip-summary' => summary(),
    'dashboard' => dashboard(),
    'risky-events' => riskyEvents(),
    _ => home(),
  };
  Duration workedBetween(DateTime from, DateTime until) {
    var total = Duration.zero;
    final all = [
      ...s.trips,
      if (s.activeTrip != null && !s.trips.any((t) => t.id == s.activeTrip!.id))
        s.activeTrip!,
    ];
    for (final t in all) {
      final j = t.toJson();
      var start =
          DateTime.tryParse(j['started_at']?.toString() ?? '')?.toLocal() ??
              (s.activeTrip?.id == t.id ? s.tripStarted?.toLocal() : null);
      var end =
          DateTime.tryParse(j['completed_at']?.toString() ?? '')?.toLocal() ??
              (s.activeTrip?.id == t.id ? DateTime.now() : null);
      if (start == null || end == null) continue;
      if (start.isBefore(from)) start = from;
      if (end.isAfter(until)) end = until;
      if (end.isAfter(start)) total += end.difference(start);
    }
    return total;
  }

  // "See All" always lands on every trip, with no company or status filter.
  void seeAllTrips() => _RiderTripHistoryParts(this)._featureSeeAllTrips();

  Widget home() => _RiderHomeParts(this)._featureHome();

  // Diagnostic view for real ESP32 BLE telemetry. This view is deliberately
  // available in iOS Release builds and never substitutes demo values.
  void showLiveSensorReadings() => _RiderDeviceParts(this)._featureShowLiveSensorReadings();

  Widget device() => _RiderDeviceParts(this)._featureDevice();

  Widget profile() => _RiderProfileParts(this)._featureProfile();

  Widget field(
      TextEditingController c,
      String label,
      double top, {
        TextInputType? keyboard,
      }) => Positioned(
    left: 78,
    top: top,
    width: 270,
    height: 26,
    child: Semantics(
      label: label,
      textField: true,
      child: TextField(
        controller: c,
        keyboardType: keyboard,
        style: const TextStyle(
          fontFamily: 'Inter',
          letterSpacing: 0,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: Color(0xFF1F1A33),
          height: 1,
        ),
        decoration: InputDecoration(
          isDense: true,
          filled: false,
          border: InputBorder.none,
          focusedBorder: InputBorder.none,
          enabledBorder: InputBorder.none,
          contentPadding: EdgeInsets.zero,
        ),
        textInputAction: TextInputAction.next,
      ),
    ),
  );
  Widget editProfile() => _RiderProfileParts(this)._featureEditProfile();
  Widget companies() => _RiderCompanyParts(this)._featureCompanies();

  DateTime? tripTime(DeliveryTrip t) => _RiderTripHistoryParts(this)._featureTripTime(t);

  String tripSection(DeliveryTrip t) => _RiderTripHistoryParts(this)._featureTripSection(t);

  // ---------------------------------------------------------------- My Trips
  static const _tripStatuses = ['All', 'Planned', 'In progress', 'Completed'];

  String tripStatus(DeliveryTrip t) => _RiderTripHistoryParts(this)._featureTripStatus(t);

  /// Companies the rider can filter by: linked companies plus any on trips.
  // Filter chips: every linked company (same order as Home), then any other
  // company a trip belongs to. Grows on its own as companies are added.
  List<String> tripCompanies() => _RiderTripHistoryParts(this)._featureTripCompanies();

  String liveTripSection(DeliveryTrip t) => _RiderTripHistoryParts(this)._featureLiveTripSection(t);

  /// In progress first, then Planned, then Completed; newest first in each.
  List<DeliveryTrip> sortedTrips(Iterable<DeliveryTrip> trips) => _RiderTripHistoryParts(this)._featureSortedTrips(trips);

  Widget liveTrips() => _RiderTripHistoryParts(this)._featureLiveTrips();

  TextStyle tripText(double size, FontWeight weight, Color color) => TextStyle(
    fontFamily: 'Inter',
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: 1.25,
  );

  Widget tripChip(String label, bool selected, VoidCallback onTap) => Material(
    color: selected ? const Color(0xFF6D2BD9) : Colors.white,
    shape: StadiumBorder(
      side: BorderSide(
        color: selected ? const Color(0xFF6D2BD9) : const Color(0xFFE6E0F5),
      ),
    ),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Text(
          label,
          style: tripText(
            13.5,
            FontWeight.w600,
            selected ? Colors.white : const Color(0xFF7D7799),
          ),
        ),
      ),
    ),
  );

  // Company colours, shared by Home (company row + trip circles) and Trips.
  // The first three are the design's yellow, red and orange; more companies
  // continue with the extra colours.
  static const _avatarColors = [
    Color(0xFFFFC83D),
    Color(0xFFE5384F),
    Color(0xFFF59E0B),
    Color(0xFF7C3AED),
    Color(0xFF10B981),
    Color(0xFF3B82F6),
  ];

  // Linked companies in a stable (alphabetical) order, so each company keeps
  // the same colour and place everywhere.
  List<String> companyNames() {
    final names = {
      for (final c in s.companyRecords)
        if ((c['name'] ?? '').toString().isNotEmpty) c['name'].toString(),
    }.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return names;
  }

  Color companyColor(String name) {
    final i = companyNames().indexOf(name);
    return _avatarColors[(i >= 0 ? i : name.codeUnits.fold(0, (a, b) => a + b)) %
        _avatarColors.length];
  }

  // Dark letter on yellow, white on the other colours (as in the design).
  Color letterColor(Color background) => background == _avatarColors[0]
      ? const Color(0xFF1F1A33)
      : Colors.white;

  // A letter centred in an artwork circle (centre cx, cy and radius r, in
  // artwork points). The artwork letters sit at fixed x positions made for
  // the sample letters, so real initials drift off-centre.
  Widget circleLetter(double cx, double cy, double r, String letter,
      double size, Color color) =>
      Positioned(
        left: cx - r,
        top: cy - r,
        width: 2 * r,
        height: 2 * r,
        child: IgnorePointer(
          child: Center(
            child: Text(
              letter,
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: size,
                height: 1,
                color: color,
              ),
            ),
          ),
        ),
      );

  Widget tripCard(DeliveryTrip t) => _RiderTripHistoryParts(this)._featureTripCard(t);

  Widget tripsEmpty() => _RiderTripHistoryParts(this)._featureTripsEmpty();

  Future<void> showTripFilter() => _RiderTripHistoryParts(this)._featureShowTripFilter();

  Widget liveTripRows(List<DeliveryTrip> records) => _RiderTripHistoryParts(this)._featureLiveTripRows(records);
  String tripCount(String company) => _RiderCompanyParts(this)._featureTripCount(company);

  // One row per linked company, in the same order and colours as Home.
  Widget liveCompanyRows() => _RiderCompanyParts(this)._featureLiveCompanyRows();
  Widget trips() => _RiderTripHistoryParts(this)._featureTrips();

  Map<String, String?> tripValues() => _RiderTripDetailsParts(this)._featureTripValues();

  // Status pill drawn natively (the artwork pill only fits "New"), right
  // edge at x=356, centred on y=160, same colours as the Trips list.
  Widget statusPill(DeliveryTrip t,
      {double right = 390 - 356,
        double top = 147,
        double height = 26,
        double fontSize = 12.5}) {
    final status = tripStatus(t);
    final (bg, fg) = switch (status) {
      'Completed' => (const Color(0xFFE3F6EA), const Color(0xFF15904D)),
      'In progress' => (const Color(0xFFFFF1DC), const Color(0xFFB45309)),
      _ => (const Color(0xFFF1ECFD), const Color(0xFF6D2BD9)),
    };
    return Positioned(
      right: right,
      top: top,
      height: height,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: height * 0.46),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(height / 2),
        ),
        child: Text(
          status,
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: fontSize,
            height: 1,
            color: fg,
          ),
        ),
      ),
    );
  }

  Widget details() => _RiderTripDetailsParts(this)._featureDetails();
  Widget route() => _RiderTripDetailsParts(this)._featureRoute();
  // Text placed on a baseline in the artwork's coordinates, like the scene's
  // own texts.
  Widget baselineText(double x, double baseline, Widget child) => Positioned(
    left: x,
    top: 0,
    child: IgnorePointer(
      child: Baseline(
        baseline: baseline,
        baselineType: TextBaseline.alphabetic,
        child: child,
      ),
    ),
  );

  Widget progress() => _RiderActiveTripParts(this)._featureProgress();

  Widget summary() => _RiderSummaryParts(this)._featureSummary();

  Widget dashboard() => _RiderDashboardParts(this)._featureDashboard();

  Widget riskyEvents() => _RiderRiskyEventsParts(this)._featureRiskyEvents();
}

String initials(String value) => value
    .trim()
    .split(RegExp(r'\s+'))
    .where((s) => s.isNotEmpty)
    .take(2)
    .map((s) => s[0])
    .join()
    .toUpperCase();
String shortId(String value) =>
    value.length > 12 ? value.substring(0, 8).toUpperCase() : value;
String vector(dynamic v) => v is List
    ? v.map((x) => x is num ? x.toStringAsFixed(3) : '—').join('   ')
    : '—';


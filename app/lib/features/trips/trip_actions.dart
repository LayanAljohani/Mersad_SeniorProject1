// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../rider/rider_page.dart';

extension _RiderTripActionParts on _RiderPageState {
  Future<void> _featureOpenTrip(DeliveryTrip t) async {
    await s.loadTrip(t);
    if (!mounted) return;
    // A trip that already started opens on Trip in Progress (End Trip),
    // not on Trip Details with Start Trip again.
    if (!t.complete && t.status == 'active') {
      s.activeTrip ??= t;
      go('trip-in-progress');
      return;
    }
    if (!s.previewMode && t.status == 'planned' && t.hasDestinationCoordinates) {
      try {
        await s.prepareTripRoute(t);
      } catch (e) {
        if (mounted) toast(context, readableError(e));
      }
    }
    if (mounted) go(t.complete ? 'trip-summary' : 'trip-details');
  }

  Future<void> _featureStart() async {
    final t = trip;

    if (t == null) {
      throw StateError('No assigned trip is available');
    }

    if (s.demoDevice == null &&
        (!s.gateway.bleConnected ||
            !s.telemetryAvailable ||
            s.transport != 'ble')) {

      final connect = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Device Required'),
          content: const Text(
            'Connect your MERSAD device before starting a trip.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Connect Device'),
            ),
          ],
        ),
      );

      if (mounted && connect == true) {
        final page = GoRouterState.of(context).uri.pathSegments.last;
        go('connect-device?from=$page');
      }

      return;
    }

    // Route estimates are optional: GPS or routing failures must not prevent
    // recording a trip with the connected device. Estimates load on trip open.
    await s.startTrip(t);
    if (mounted) go('trip-in-progress');
    // The trip has started. Refreshing the server must not hold its screen closed.
    unawaited(s.connectTelemetry().catchError((Object e) {
      s.lastError = readableError(e);
    }));
  }

  Future<void> _featureFinish() async {
    await s.finishTrip();
    if (s.selectedTrip != null) await s.loadTrip(s.selectedTrip!);
    // After End Trip the rider sees the Trip Summary (Figma); its Done button
    // then opens the full Dashboard with the trip's data.
    if (mounted) go('trip-summary?ended=1');
  }
}

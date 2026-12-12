// Moved implementations; the owning state and lifecycle remain unchanged.
part of 'app_state.dart';

extension _StateWorkspaceParts on AppState {
  Future<void> _featureRefreshWorkspace() async {
    if (token.isEmpty || previewMode) return;

    if (companyPending) {
      companyRecords = [];
      companies.clear();
      _serverTrips = [];
      events = [];
      riders = [];
      analytics = {};
      companyCode = '';

      return;
    }

    final epoch = _sessionEpoch, owner = userId;

    final manager = role == 'manager';

    final formerActive = activeTrip;

    final data = await Future.wait([
      api('/companies'),
      api('/trips'),
      api('/events'),
      api('/analytics'),
      if (manager) api('/riders'),
    ]);

    if (!_currentSession(epoch)) return;

    final nextTrips = (data[1] as List)
        .map(
            (v) => DeliveryTrip.fromJson(
            Map<String, dynamic>.from(v)
        )
    )
        .toList();

    final finishedLocally =
    await gateway.pendingFinishes(owner);

    final pending =
    await gateway.pendingCount(owner);

    if (!_currentSession(epoch)) return;

    companyRecords = (data[0] as List)
        .map(
            (v) => Map<String, dynamic>.from(v)
    )
        .toList();

    companies
      ..clear()
      ..addAll(
          companyRecords.map(
                  (v) => v['name'] as String
          )
      );

    if (manager && companyRecords.isNotEmpty) {
      companyName = companyRecords.first['name'];
      companyCode = companyRecords.first['code'];
    }

    _serverTrips = nextTrips;

    events = (data[2] as List)
        .map(
            (v) => Map<String, dynamic>.from(v)
    )
        .toList();

    analytics = Map<String, dynamic>.from(data[3]);

    riders = manager
        ? (data[4] as List)
        .map(
            (v) => Map<String, dynamic>.from(v)
    )
        .toList()
        : [];

    for (final t in _serverTrips) {
      if (finishedLocally.contains(t.id)) {
        t.restoreState('completed');
      }
    }

    activeTrip = null;

    for (final trip in _serverTrips) {
      if (trip.status == 'active') {
        activeTrip = trip;
        break;
      }
    }

    if (activeTrip == null &&
        formerActive != null &&
        !finishedLocally.contains(formerActive.id) &&
        pending > 0) {
      activeTrip = formerActive;
    }

    serverAvailable = true;

    lastError = '';

    if (!_disposed) {
      _publishStateUpdate();
    }
  }
}
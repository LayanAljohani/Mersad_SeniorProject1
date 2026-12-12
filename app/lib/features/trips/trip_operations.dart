// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../state/app_state.dart';

extension _StateTripParts on AppState {
  Future<DeliveryTrip> _featureCreateTrip(
      String pickup,
      String destination, {
        String? companyId,
        double? speedLimitKph,
        double? destinationLatitude,
        double? destinationLongitude,
      }) async {
    if (previewMode) {
      final trip = DeliveryTrip(
        'DEMO-${trips.length + 1}',
        companies.isEmpty ? 'Personal trip' : companies.first,
        pickup,
        destination,
        0,
      );

      _previewTrips.insert(0, trip);
      _publishStateUpdate();

      return trip;
    }

    final data = await api(
      '/trips',
      method: 'POST',
      body: {
        'pickup': pickup,
        'destination': destination,
        'company_id': companyId,
        if (destinationLatitude != null)
          'destination_latitude': destinationLatitude,
        if (destinationLongitude != null)
          'destination_longitude': destinationLongitude,
        'speed_limit_kph': speedLimitKph,
        'capture_transport': gateway.supported ? 'ble' : 'usb',
      },
    );

    await refreshWorkspace();

    return trips.firstWhere((t) => t.id == data['id']);
  }

  Future<DeliveryTrip> _featurePrepareTripRoute(
      DeliveryTrip trip
      ) async {
    if (previewMode || trip.status != 'planned') return trip;

    if (!trip.hasDestinationCoordinates) {
      throw StateError(
          'Trip destination coordinates are required'
      );
    }

    final epoch = _sessionEpoch;

    if (!gpsFixed && gateway.supported) {
      await gateway.startLocation(
          background: activeTrip != null
      );

      for (var i = 0; i < 30 && !gpsFixed; i++) {
        if (!_currentSession(epoch)) {
          throw StateError('Account changed');
        }

        await Future<void>.delayed(
            const Duration(milliseconds: 500)
        );

        _selectPosition();
      }
    }

    if (!_currentSession(epoch)) {
      throw StateError('Account changed');
    }

    _selectPosition();

    final fix = position;

    if (!gpsFixed ||
        fix == null ||
        fix['latitude'] is! num ||
        fix['longitude'] is! num) {
      throw StateError(
          'Waiting for a valid GPS location'
      );
    }

    final data = await api(
      '/trips/${trip.id}/route',
      method: 'POST',
      timeout: const Duration(seconds: 25),
      body: {
        'start_latitude': fix['latitude'],
        'start_longitude': fix['longitude'],
      },
    );

    if (!_currentSession(epoch)) {
      throw StateError('Account changed');
    }

    // The route endpoint returns the trip record without the joined company name.
    final updated = DeliveryTrip.fromJson({
      ...trip.toJson(),
      ...Map<String, dynamic>.from(data),
    });

    final index = _serverTrips.indexWhere(
            (t) => t.id == trip.id
    );

    if (index >= 0) {
      _serverTrips[index] = updated;
    }

    if (selectedTrip?.id == trip.id) {
      selectedTrip = updated;

      tripDetail = {
        ...tripDetail,
        ...updated.toJson(),
      };
    }

    await save();

    return updated;
  }

  Future<void> _featureStartTrip(
      DeliveryTrip trip
      ) async {
    final epoch = _sessionEpoch, owner = userId;

    if (activeTrip?.id == trip.id) return;

    if (activeTrip != null &&
        activeTrip!.id != trip.id) {
      throw StateError(
          'Finish the active trip first'
      );
    }

    if (trip.complete) {
      throw StateError('This trip is completed');
    }

    if (!trip.state.canStart) {
      throw StateError('This trip cannot be started');
    }

    // A sample motorcycle (demo device) may start a trip for testing.
    if (!previewMode &&
        demoDevice == null &&
        (!gateway.bleConnected ||
            !telemetryAvailable ||
            transport != 'ble')) {
      throw StateError(
        'Connect your MERSAD device before starting a trip.',
      );
    }

    final started = DateTime.now().toUtc();

    if (!previewMode) {
      try {
        await api(
          '/trips/${trip.id}/start',
          method: 'POST',
          body: {
            'started_at': started.toIso8601String(),
          },
        );
      } catch (e) {
        if (!_currentSession(epoch) ||
            e is ApiException ||
            !gateway.supported) {
          rethrow;
        }

        await gateway.enqueue(
          owner,
          trip.id,
          {
            'started_at': started.toIso8601String(),
          },
          kind: 'start',
        );
      }
    }

    if (!_currentSession(epoch)) {
      throw StateError('Account changed');
    }

    activeTrip = trip;

    _acceptRecording = true;

    selectedTrip = trip;

    trip.start();

    tripStarted = started;

    trip.record['started_at'] =
        started.toIso8601String();

    if (gateway.supported && !previewMode) {
      try {
        await gateway.startLocation(background: true);
      } catch (e) {
        if (_currentSession(epoch)) {
          lastError = readableError(e);
        }
      }
    }

    if (_currentSession(epoch)) {
      await save();
    }
  }

  Future<void> _featureFinishTrip() async {
    final epoch = _sessionEpoch, owner = userId;

    final trip = activeTrip;

    if (trip == null) return;

    if (!trip.state.canFinish) {
      throw StateError('This trip cannot be finished');
    }

    _acceptRecording = false;

    await _recording;

    if (!_currentSession(epoch)) {
      throw StateError('Account changed');
    }

    final completed = DateTime.now().toUtc();

    trip.record['completed_at'] =
        completed.toIso8601String();

    if (!previewMode) {
      // A demo trip has no device queue: finish it on the server directly.
      if (gateway.supported && demoDevice == null) {
        await gateway.enqueue(
          owner,
          trip.id,
          {
            'completed_at': completed.toIso8601String(),
          },
          kind: 'finish',
        );

        if (!_currentSession(epoch)) {
          throw StateError('Account changed');
        }

        activeTrip = null;

        await flushQueue();

      } else {
        await api(
          '/trips/${trip.id}/finish',
          method: 'POST',
          body: {
            'completed_at': completed.toIso8601String(),
          },
        );
      }
    }

    if (!_currentSession(epoch)) {
      throw StateError('Account changed');
    }

    trip.finish();

    selectedTrip = trip;

    activeTrip = null;

    tripStarted = null;

    await gateway.stopLocation();

    if (_currentSession(epoch)) {
      await save();
    }
  }

  Future<void> _featureLoadTrip(
      DeliveryTrip trip
      ) async {
    final epoch = _sessionEpoch,
        request = ++_tripDetailRequest;

    selectedTrip = trip;

    tripDetail = {};

    if (!previewMode) {
      Map<String, dynamic> detail;

      try {
        detail = Map<String, dynamic>.from(
            await api('/trips/${trip.id}')
        );
      } catch (e) {
        if (!_currentSession(epoch) || e is ApiException) {
          rethrow;
        }

        detail = {};
      }

      if (!_currentSession(epoch) ||
          request != _tripDetailRequest) {
        return;
      }

      tripDetail = detail;
    }

    if (_currentSession(epoch)) {
      _publishStateUpdate();
    }
  }
}
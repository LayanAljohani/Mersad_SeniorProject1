// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../state/app_state.dart';

extension _StateTelemetryParts on AppState {
  Future<void> _featureConnectTelemetry() async {
    final epoch = _sessionEpoch;
    _poll?.cancel();
    await _fetchTelemetry();
    if (_currentSession(epoch)) {
      _poll = Timer.periodic(
        const Duration(seconds: 2),
            (_) => _fetchTelemetry(),
      );
    }
  }

  Future<void> _featureFetchTelemetry() async {
    if (_polling || _disposed) return;
    _polling = true;
    final epoch = _sessionEpoch;
    final mobileReceipt = _lastMobileReceipt;
    final mobileFresh =
        _lastMobileReceipt != null &&
            DateTime.now().toUtc().difference(_lastMobileReceipt!).inMilliseconds <=
                3500;
    try {
      if (gateway.supported) {
        if (!mobileFresh) {
          telemetry = null;
          telemetryAvailable = false;
          deviceLinked = false;
          _latestCapture = null;
          transport = gateway.phoneGps == null ? 'ble' : 'phone';
          telemetryMessage = gateway.bleConnected
              ? 'Waiting for Bluetooth readings'
              : 'Bluetooth device disconnected';
        }
        await api('/health');
        if (!_currentSession(epoch)) return;
      } else if (!mobileFresh) {
        final data = Map<String, dynamic>.from(await api('/telemetry'));
        if (!_currentSession(epoch)) return;
        // A delayed USB response must not replace a newer mobile record.
        if (_lastMobileReceipt != mobileReceipt) return;
        telemetry = data;
        telemetryAvailable = data['fresh'] == true && data['status'] != null;
        deviceLinked = telemetryAvailable;
        transport = 'usb';
        _latestCapture =
            DateTime.tryParse(data['received_at'] ?? '') ??
                DateTime.now().toUtc();
        telemetryMessage = telemetryAvailable
            ? 'Live device via gateway'
            : data['message'] ?? 'Waiting for device';
      }
      if (!_currentSession(epoch)) return;
      serverAvailable = true;
      if (token.isNotEmpty && !previewMode) {
        await flushQueue();
        await refreshWorkspace();
        final current = activeTrip;
        if (_currentSession(epoch) && current != null &&
            selectedTrip?.id == current.id) {
          final request = _tripDetailRequest;
          final detail = Map<String, dynamic>.from(await api('/trips/${current.id}'));
          if (_currentSession(epoch) && request == _tripDetailRequest &&
              activeTrip?.id == current.id && selectedTrip?.id == current.id) {
            tripDetail = detail;
          }
        }
      }
    } catch (_) {
      if (!_currentSession(epoch)) return;
      serverAvailable = false;
      if (!mobileFresh) {
        telemetryAvailable = false;
        deviceLinked = false;
        telemetryMessage = 'Server unavailable';
      }
    } finally {
      _polling = false;
      if (_currentSession(epoch)) {
        _selectPosition();
        _publishStateUpdate();
      }
    }
  }

  void _featureSelectPosition() {
    final status = deviceStatus;
    final external = telemetryAvailable && status != null
        ? externalGps(status, _latestCapture ?? DateTime.now().toUtc())
        : null;
    position = chooseGps(
      external,
      gateway.phoneGps,
      DateTime.now().toUtc(),
      previousSource: _positionSource,
    );
    _positionSource = position?['position_source'];
  }

  Future<void> _featureReceiveMobile(
      Map<String, dynamic> r,
      DateTime capture,
      double? uncertainty,
      DeliveryTrip? acceptedTrip,
      String acceptedUser,
      Map<String, dynamic>? phoneReading,
      int acceptedEpoch,
      bool acceptedPreview,
      ) async {
    if (_disposed) return;
    final recordTransport =
    r['boot_id']?.toString().startsWith('phone-') == true ? 'phone' : 'ble';
    if (_currentSession(acceptedEpoch)) {
      _lastMobileReceipt = DateTime.now().toUtc();
      _latestCapture = capture;
      transport = r['boot_id']?.toString().startsWith('phone-') == true
          ? 'phone'
          : 'ble';
      telemetry = {
        'status': r,
        'fresh': true,
        'source': transport,
        'received_at': _lastMobileReceipt!.toIso8601String(),
      };
      telemetryAvailable = true;
      deviceLinked = transport == 'ble';
      telemetryMessage = transport == 'ble'
          ? 'Live Bluetooth device'
          : 'Phone GPS active; IMU disconnected';
      _selectPosition();
    }
    final trip = acceptedTrip;
    if (trip != null &&
        !acceptedPreview &&
        acceptedUser.isNotEmpty &&
        trip.captureTransport != 'usb') {
      bool fresh(String key) =>
          (r[key] as num? ?? -1) >= 0 && (r[key] as num? ?? 99999) <= 3000;
      final age =
      ((r['linear_age_ms'] as num? ?? -1) >= 0
          ? (r['linear_age_ms'] as num)
          : (r['accel_age_ms'] as num? ?? -1))
          .toInt();
      await gateway.enqueue(acceptedUser, trip.id, {
        'captured_at': capture.toUtc().toIso8601String(),
        'device_ms': r['ms'],
        'boot_id': r['boot_id'] ?? 'legacy',
        'source': recordTransport,
        'external_gps': externalGps(r, capture),
        'phone_gps': phoneReading,
        'accel': fresh('accel_age_ms') ? r['accel_mps2'] : null,
        'gyro': fresh('gyro_age_ms') ? r['gyro_radps'] : null,
        'linear_accel': fresh('linear_age_ms') ? r['linear_accel_mps2'] : null,
        if (age >= 0 && age <= 60000) 'sensor_age_ms': age,
        'clock_uncertainty_ms': ?uncertainty,
        if (r['motion_sample_count'] is num &&
            r['motion_window_start_ms'] is num &&
            r['motion_window_end_ms'] is num)
          'motion_window': {
            'start_ms': r['motion_window_start_ms'],
            'end_ms': r['motion_window_end_ms'],
            'sample_count': r['motion_sample_count'],
            'peak_mps2': r['motion_window_peak_mps2'],
            'gyro_peak_radps': r['gyro_window_peak_radps'],
            'over_threshold_ms': r['motion_over_threshold_ms'],
            'rms_mps2': r['motion_window_rms_mps2'],
          },
      });
      final pending = await gateway.pendingCount(acceptedUser);
      if (_currentSession(acceptedEpoch)) {
        queuedSamples = pending;
        unawaited(flushQueue());
      }
    }
    if (_currentSession(acceptedEpoch)) _publishStateUpdate();
  }
}

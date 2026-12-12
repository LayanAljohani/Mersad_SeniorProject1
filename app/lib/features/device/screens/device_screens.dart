// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../rider/rider_page.dart';

extension _RiderDeviceParts on _RiderPageState {
  Future<void> _featureUnlink() async {
    if (!deviceConnected && s.pairedDeviceId == null) {
      toast(context,
          "You haven't connected a device yet, so there is nothing to unlink.");
      return;
    }
    await s.gateway.disconnect();
    s.disconnectDevice();
    s.pairedDeviceId = null;
    await s.save();
  }

  void _featureShowLiveSensorReadings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFF8F6FC),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: StreamBuilder<int>(
          stream: Stream<int>.periodic(
            const Duration(milliseconds: 500),
                (count) => count,
          ),
          builder: (context, _) {
            final receiving = s.liveBleReading;
            final status = receiving ? s.deviceStatus : null;

            String number(dynamic value, {int digits = 3}) =>
                value is num ? value.toStringAsFixed(digits) : '—';

            String vector(dynamic value) {
              if (value is! List || value.length < 3) return '—';
              return 'X: ${number(value[0])}   '
                  'Y: ${number(value[1])}   '
                  'Z: ${number(value[2])}';
            }

            String age(dynamic value) =>
                value is num && value >= 0 ? '${value.toInt()} ms' : '—';

            Widget reading(String title, String value, {String? note}) =>
                Padding(
                  padding: const EdgeInsets.only(bottom: 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF6D6480),
                            fontWeight: FontWeight.w600,
                          )),
                      const SizedBox(height: 4),
                      Text(value,
                          style: const TextStyle(
                            fontSize: 15,
                            color: Color(0xFF241A36),
                            fontWeight: FontWeight.w700,
                          )),
                      if (note != null)
                        Text(note,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF80758F),
                            )),
                    ],
                  ),
                );

            final hasGps = status?['fix_ok'] == true &&
                status?['latitude'] is num &&
                status?['longitude'] is num;
            return Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Live ESP32 readings',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF2F194B),
                        )),
                    const SizedBox(height: 8),
                    Text(
                      receiving
                          ? 'Receiving recent BLE status messages'
                          : s.gateway.bleConnected
                          ? 'Connected, but no recent status message'
                          : 'BLE disconnected',
                      style: TextStyle(
                        color: receiving
                            ? const Color(0xFF15904D)
                            : const Color(0xFF9B5B17),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 18),
                    reading('Sequence (ESP32)',
                        status?['seq']?.toString() ?? '—'),
                    reading('Accelerometer (m/s²)',
                        vector(status?['accel_mps2']),
                        note: 'Sensor age: ${age(status?['accel_age_ms'])}'),
                    reading('Gyroscope (rad/s)',
                        vector(status?['gyro_radps']),
                        note: 'Sensor age: ${age(status?['gyro_age_ms'])}'),
                    reading('IMU connected',
                        status?['imu_connected'] == true ? 'Yes' : 'No / Unknown'),
                    reading(
                      'External GPS',
                      hasGps
                          ? '${number(status?['latitude'], digits: 6)}, '
                          '${number(status?['longitude'], digits: 6)}'
                          : 'Waiting for valid GPS fix',
                    ),
                    reading('Selected GPS source', s.gpsSourceLabel),
                    reading('Device speed',
                        hasGps && s.externalFixed && status?['speed_mps'] is num &&
                            (status!['speed_mps'] as num) >= 0
                            ? '${number((status!['speed_mps'] as num) * 3.6, digits: 1)} km/h'
                            : '—'),
                    const Text(
                      'Values come only from recent ESP32 BLE messages; '
                          'a connected Bluetooth device alone is not proof of new readings.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF80758F)),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _featureDevice() {
    final connected = deviceConnected;
    final demo = s.demoDevice;
    final imu =
        connected &&
            (demo != null ||
                s.telemetryAvailable &&
                    s.deviceStatus?['imu_connected'] == true);
    final values = <String, String?>{};
    if (!s.previewMode) {
      values.addAll({
        if (demo != null) 'MERSAD-ESP32': demo['name'],
        'MAC: DC:A6:32:9F:B1:4C': demo != null
            ? 'ID: ${demo['device']}'
            : s.pairedDeviceId == null
            ? 'ID: —'
            : 'ID: ${s.pairedDeviceId}',
        'Active': imu ? 'Active' : 'Unavailable',
        'Real-time': s.queuedSamples > 0
            ? '${s.queuedSamples} queued'
            : s.serverAvailable
            ? 'Real-time'
            : 'Offline',
      });
    }
    // The status pill is drawn here so it hugs its word; the artwork's
    // pill was wider than "Connected" and left an empty gap at its end.
    final on = s.previewMode || connected;
    values['Connected'] = null;
    // Bluetooth's own "Connected" shares the word, so give it its value.
    values['Connected_2'] = on ? 'Connected' : 'Disconnected';
    // Starts in the same column as the Bluetooth / IMU / Data Sync statuses
    // below, so the "Connected" words line up.
    final pill = Positioned(
      left: 244,
      top: 379,
      width: 120,
      height: 22,
      child: IgnorePointer(
        child: Align(
          alignment: Alignment.centerLeft,
          // Smaller pill: 22pt tall, 11pt text, tight padding.
          child: Container(
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? const Color(0xFFDDF3E6) : const Color(0xFFECE8F6),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Text(
              on ? 'Connected' : 'Disconnected',
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: 11,
                height: 1,
                color: on ? const Color(0xFF15904D) : const Color(0xFF9A94AE),
              ),
            ),
          ),
        ),
      ),
    );
    return RiderScene(
      scene: 'my-device',
      hiddenElements: const {'Vector_22'},
      overlays: [
        pill,
        Positioned(
          left: 22,
          top: 706,
          width: 346,
          height: 42,
          child: Material(
            color: const Color(0xFF6D2BD9),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: showLiveSensorReadings,
              borderRadius: BorderRadius.circular(12),
              child: const Center(
                child: Text(
                  'View Live Sensor Readings',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
      // Name and ID stop before the pill.
      textWidths: const {'MERSAD-ESP32': 150, 'MAC: DC:A6:32:9F:B1:4C': 150},
      textColors: s.previewMode
          ? const {}
          : {
        'Connected': connected
            ? const Color(0xFF15904D)
            : const Color(0xFF9A94AE),
        'Connected_2': connected
            ? const Color(0xFF15904D)
            : const Color(0xFF9A94AE),
        'Active': imu ? const Color(0xFF15904D) : const Color(0xFF9A94AE),
        'Real-time': s.serverAvailable
            ? const Color(0xFF6D2BD9)
            : const Color(0xFF9A94AE),
      },
      paintOverrides: s.previewMode
          ? const {}
          : {
        'Vector_25': connected
            ? const Color(0xFF15904D)
            : const Color(0xFF9A94AE),
        'Vector_27': imu
            ? const Color(0xFF15904D)
            : const Color(0xFF9A94AE),
        'Vector_29': s.serverAvailable
            ? const Color(0xFF6D2BD9)
            : const Color(0xFF9A94AE),
      },
      values: values,
      actions: [
        back(),
        ...navigation(),
        action('Device Settings', 22, 568, 346, 52, () => go('connect-device?from=my-device')),
        action('Unlink Device', 22, 632, 346, 54, () => run(unlink)),
      ],
    );
  }
}

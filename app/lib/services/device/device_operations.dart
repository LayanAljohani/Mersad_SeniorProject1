// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../state/app_state.dart';

extension _StateDeviceParts on AppState {
  Future<List<Map<String, dynamic>>> _featureScanBluetooth() => gateway.scan();

  Future<void> _featureConnectBluetooth(String id) async {
    final alreadyPaired =
        pairedDeviceId == id && gateway.connectedDeviceId == id;
    await gateway.connect(id);
    if (alreadyPaired) return;
    pairedDeviceId = id;
    await save();
    await connectTelemetry();
  }

  Future<void> _featureEnablePhoneGps() async {
    await gateway.startLocation(background: activeTrip != null);
    await connectTelemetry();
  }

  void _featureDisconnectDevice() {
    _poll?.cancel();
    unawaited(gateway.disconnect());
    deviceLinked = false;
    demoDevice = null;
    telemetryAvailable = false;
    telemetryMessage = 'Not connected';
    if (!_disposed) _publishStateUpdate();
  }
}

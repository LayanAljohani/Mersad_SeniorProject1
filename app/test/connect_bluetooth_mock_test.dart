import 'package:flutter_test/flutter_test.dart';
import 'package:mersad_app/state/app_state.dart';
import 'package:mersad_app/services/device/mobile_gateway.dart';

// Test double: no physical Bluetooth connection is opened.
class MockGateway extends MobileGateway {
  String? mockConnectedId;
  Object? connectionError;
  final List<String> connectionRequests = [];

  @override
  String? get connectedDeviceId => mockConnectedId;

  @override
  Future<void> connect(String id) async {
    connectionRequests.add(id);
    final error = connectionError;
    if (error != null) throw error;
    mockConnectedId = id;
  }

  @override
  Future<void> dispose() async {}
}

// Isolate storage and telemetry; retain the real connectBluetooth method.
class TestAppState extends AppState {
  TestAppState(MockGateway gateway) : super(gateway: gateway, persist: false);

  final List<String?> savedDeviceIds = [];
  int telemetryCalls = 0;

  @override
  Future<void> save() async {
    savedDeviceIds.add(pairedDeviceId);
  }

  @override
  Future<void> connectTelemetry() async {
    telemetryCalls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const deviceId = 'device-001';
  late MockGateway gateway;
  late TestAppState app;

  setUp(() {
    gateway = MockGateway();
    app = TestAppState(gateway);
  });

  tearDown(() => app.dispose());

  test('TC1 - Connect a new device', () async {
    await app.connectBluetooth(deviceId);
    expect(gateway.connectionRequests, [deviceId]);
    expect(app.pairedDeviceId, deviceId);
    expect(app.savedDeviceIds, [deviceId]);
    expect(app.telemetryCalls, 1);
  });

  test('TC2 - Device already paired and connected', () async {
    app.pairedDeviceId = deviceId;
    gateway.mockConnectedId = deviceId;

    await app.connectBluetooth(deviceId);
    expect(gateway.connectionRequests, [deviceId]);
    expect(app.pairedDeviceId, deviceId);
    expect(app.savedDeviceIds, isEmpty);
    expect(app.telemetryCalls, 0);
  });

  test('TC3 - Bluetooth connection fails', () async {
    app.pairedDeviceId = 'previous-device';
    final error = StateError('Connection failed');
    gateway.connectionError = error;
    await expectLater(app.connectBluetooth(deviceId), throwsA(same(error)));
    expect(gateway.connectionRequests, [deviceId]);
    expect(app.pairedDeviceId, 'previous-device');
    expect(app.savedDeviceIds, isEmpty);
    expect(app.telemetryCalls, 0);
  });
}
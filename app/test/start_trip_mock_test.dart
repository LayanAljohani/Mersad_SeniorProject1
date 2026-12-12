import 'package:flutter_test/flutter_test.dart';
import 'package:mersad_app/state/app_state.dart';
import 'package:mersad_app/services/device/mobile_gateway.dart';
import 'package:http/testing.dart';

// Test doubles: no real BLE, GPS, storage or HTTP calls.
class MockGateway extends MobileGateway {
  bool isSupported = true;
  Object? locationError;
  Future<void> Function()? onLocation;
  int locationCalls = 0;
  bool? backgroundRequested;
  final queued = <Map<String, dynamic>>[];
  bool _bleConnected = false;

  @override
  bool get bleConnected => _bleConnected;
  set bleConnected(bool value) => _bleConnected = value;
  @override
  bool get supported => isSupported;

  @override
  Future<void> enqueue(String user, String trip,
      Map<String, dynamic> payload, {String kind = 'sample'}) async {
    queued.add({'user': user, 'trip': trip, 'kind': kind,
      'payload': Map<String, dynamic>.of(payload)});
  }

  @override
  Future<void> startLocation({bool background = false}) async {
    locationCalls++;
    backgroundRequested = background;
    await onLocation?.call();
    if (locationError != null) throw locationError!;
  }

  @override
  Future<void> disconnect() async { bleConnected = false; }

  @override
  Future<void> stopLocation() async {}

  @override
  Future<void> dispose() async {}
}

class TestAppState extends AppState {
  TestAppState(MockGateway device) : super(
    gateway: device, persist: false,
    client: MockClient((_) async => throw StateError('Unexpected HTTP call')),
  );

  Object? apiError;
  Future<void> Function()? onApi;
  final requests = <Map<String, dynamic>>[];
  int saveCalls = 0;

  @override
  Future<dynamic> api(String path, {String method = 'GET', Object? body,
    Duration timeout = const Duration(seconds: 30)}) async {
    requests.add({'path': path, 'method': method, 'body': body});
    await onApi?.call();
    if (apiError != null) throw apiError!;
    return <String, dynamic>{};
  }

  @override
  Future<void> save() async { saveCalls++; }
}

DeliveryTrip makeTrip({String id = 'trip-1', String status = 'planned'}) =>
    DeliveryTrip(id, 'Test company', 'Pickup', 'Destination', 3.0,
        status: status, captureTransport: 'ble');

Matcher stateError(String message) =>
    isA<StateError>().having((e) => e.message, 'message', message);

void main() {
  late MockGateway gateway;
  late TestAppState app;
  late DeliveryTrip trip;

  setUp(() {
    gateway = MockGateway()..bleConnected = true;
    app = TestAppState(gateway)
      ..userId = 'rider-1'
      ..transport = 'ble'
      ..telemetryAvailable = true
      ..previewMode = false
      ..demoDevice = null;
    trip = makeTrip();
  });

  tearDown(() => app.dispose());

  void expectNoStart() {
    expect(trip.status, 'planned');
    expect(app.activeTrip, isNull);
    expect(trip.record['started_at'], isNull);
    expect(gateway.queued, isEmpty);
    expect(gateway.locationCalls, 0);
    expect(app.saveCalls, 0);
  }

  void expectStarted() {
    expect(trip.status, 'active');
    expect(app.activeTrip, same(trip));
    expect(app.selectedTrip, same(trip));
    expect(app.tripStarted, isNotNull);
    expect(trip.record['started_at'], app.tripStarted!.toIso8601String());
  }

  test('TC1 - Start a planned trip successfully', () async {
    await app.startTrip(trip);
    expectStarted();
    expect(app.requests.single['path'], '/trips/trip-1/start');
    expect(app.requests.single['method'], 'POST');
    expect(app.requests.single['body'], {'started_at': trip.record['started_at']});
    expect(gateway.queued, isEmpty);
    expect(gateway.locationCalls, 1);
    expect(gateway.backgroundRequested, isTrue);
    expect(app.saveCalls, 1);
  });


  test('TC2 - Device disconnected', () async {
    gateway.bleConnected = false;
    await expectLater(app.startTrip(trip), throwsA(stateError(
        'Connect your MERSAD device before starting a trip.')));
    expectNoStart();
    expect(app.requests, isEmpty);
  });

  test('TC3 - Sensor readings unavailable', () async {
    app.telemetryAvailable = false;
    await expectLater(app.startTrip(trip), throwsA(stateError(
        'Connect your MERSAD device before starting a trip.')));
    expectNoStart();
    expect(app.requests, isEmpty);
  });

  test('TC4 - Another trip is active', () async {
    final existing = makeTrip(id: 'trip-2', status: 'active');
    app.activeTrip = existing;
    await expectLater(app.startTrip(trip),
        throwsA(stateError('Finish the active trip first')));
    expect(app.activeTrip, same(existing));
    expect(trip.status, 'planned');
    expect(app.requests, isEmpty);
    expect(gateway.locationCalls, 0);
    expect(app.saveCalls, 0);
  });

  test('TC5 - Same trip already active', () async {
    trip = makeTrip(status: 'active');
    final started = DateTime.utc(2026, 12, 12);
    trip.record['started_at'] = started.toIso8601String();
    app.activeTrip = trip;
    app.tripStarted = started;
    await app.startTrip(trip);
    expect(app.activeTrip, same(trip));
    expect(trip.status, 'active');
    expect(app.tripStarted, started);
    expect(trip.record['started_at'], started.toIso8601String());
    expect(app.requests, isEmpty);
    expect(gateway.locationCalls, 0);
    expect(app.saveCalls, 0);
  });


  test('TC6 - Trip state does not permit start', () async {
    // Real InProgressState with no activeTrip reference in AppState.
    trip = makeTrip(status: 'active');
    await expectLater(app.startTrip(trip),
        throwsA(stateError('This trip cannot be started')));
    expect(trip.status, 'active');
    expect(app.activeTrip, isNull);
    expect(app.requests, isEmpty);
  });

  test('TC7 - Network error with queue support', () async {
    app.apiError = StateError('Could not reach the server. Check your internet connection and try again.');
    await app.startTrip(trip);
    expectStarted();
    expect(gateway.queued.single, {
      'user': 'rider-1', 'trip': trip.id, 'kind': 'start',
      'payload': {'started_at': trip.record['started_at']},
    });
    expect(app.requests.length, 1);
    expect(gateway.locationCalls, 1);
    expect(app.saveCalls, 1);
  });

  test('TC8 - API rejects the start request', () async {
    const error = ApiException(409, 'Finish the active trip first');
    app.apiError = error;
    await expectLater(app.startTrip(trip), throwsA(same(error)));
    expectNoStart();
  });

  test('TC9 - Network error without queue support', () async {
    gateway.isSupported = false;
    final error = StateError('Could not reach the server. Check your internet connection and try again.');
    app.apiError = error;
    await expectLater(app.startTrip(trip), throwsA(same(error)));
    expectNoStart();
  });

  test('TC10 - Session changes during successful API request', () async {
    app.onApi = () => app.logout();
    await expectLater(app.startTrip(trip),
        throwsA(stateError('Account changed')));
    expect(trip.status, 'planned');
    expect(app.activeTrip, isNull);
    expect(gateway.queued, isEmpty);
    expect(gateway.locationCalls, 0);
    expect(app.saveCalls, 1); // logout only
  });

  test('TC11 - Session changes during failed API request', () async {
    app.onApi = () => app.logout();
    final error = StateError('Account changed');
    app.apiError = error;
    await expectLater(app.startTrip(trip), throwsA(same(error)));
    expect(trip.status, 'planned');
    expect(app.activeTrip, isNull);
    expect(gateway.queued, isEmpty);
    expect(gateway.locationCalls, 0);
    expect(app.saveCalls, 1); // logout only
  });

  test('TC12 - Location tracking fails in current session', () async {
    gateway.locationError = StateError('Enable Location Services on the phone');
    await app.startTrip(trip);
    expectStarted();
    expect(gateway.locationCalls, 1);
    expect(app.lastError, 'Enable Location Services on the phone');
    expect(app.saveCalls, 1);
  });

  test('TC13 - Session changes during location tracking failure', () async {
    gateway.onLocation = () => app.logout();
    gateway.locationError = StateError('Enable Location Services on the phone');
    await app.startTrip(trip);
    expect(gateway.locationCalls, 1);
    expect(app.activeTrip, isNull);
    expect(app.selectedTrip, isNull);
    expect(app.lastError, isNot('Enable Location Services on the phone'));
    expect(app.saveCalls, 1); // logout only; no stale-session save
  });

  test('TC14 - Successful API request without location support', () async {
    gateway.isSupported = false;
    await app.startTrip(trip);
    expectStarted();
    expect(gateway.locationCalls, 0);
    expect(app.saveCalls, 1);
  });
}
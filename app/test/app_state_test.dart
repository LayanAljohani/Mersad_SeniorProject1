import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mersad_app/services/device/mobile_gateway.dart';
import 'package:mersad_app/state/app_state.dart';

class MemoryGateway extends MobileGateway {
  final rows = <Map<String, dynamic>>[];
  int next = 1;
  @override
  bool get supported => true;
  @override
  Future<void> startLocation({bool background = false}) async {}
  @override
  Future<void> stopLocation() async {}
  @override
  Future<void> disconnect() async {}
  @override
  Future<void> dispose() async {}
  @override
  Future<void> enqueue(
      String user,
      String trip,
      Map<String, dynamic> payload, {
        String kind = 'sample',
      }) async {
    rows.add({
      'id': next++,
      'user_id': user,
      'trip_id': trip,
      'kind': kind,
      'body': payload,
    });
  }

  @override
  Future<List<Map<String, dynamic>>> pending(String user) async =>
      rows.where((r) => r['user_id'] == user).take(100).toList();
  @override
  Future<int> pendingCount(String user) async =>
      rows.where((r) => r['user_id'] == user).length;
  @override
  Future<Set<String>> pendingFinishes(String user) async => rows
      .where((r) => r['user_id'] == user && r['kind'] == 'finish')
      .map((r) => r['trip_id'] as String)
      .toSet();
  @override
  Future<void> acknowledge(List<int> ids) async {
    rows.removeWhere((r) => ids.contains(r['id']));
  }
}

class ConnectedMemoryGateway extends MemoryGateway {
  int connectionRequests = 0;

  @override
  bool bleConnected = true;

  @override
  String? get connectedDeviceId => 'connected-board';

  @override
  Future<void> connect(String id) async {
    connectionRequests++;
  }
}

void main() {
  test(
    'selecting the current device preserves running telemetry polling',
        () async {
      final gateway = ConnectedMemoryGateway();
      var apiRequests = 0;
      final state = AppState(
        persist: false,
        gateway: gateway,
        client: MockClient((request) async {
          apiRequests++;
          return http.Response('{}', 200);
        }),
      )..pairedDeviceId = 'connected-board';
      await state.connectBluetooth('connected-board');
      expect(
        gateway.connectionRequests,
        1,
        reason: 'The gateway still confirms connection readiness.',
      );
      expect(
        apiRequests,
        0,
        reason: 'Re-selecting a ready device must not restart telemetry.',
      );
      state.dispose();
    },
  );

  test('offline trip uploads start, samples and finish in order without crossing accounts', () async {
    var online = false;
    final writes = <String>[];
    final gateway = ConnectedMemoryGateway()..bleConnected = true;
    final client = MockClient((request) async {
      if (!online) throw http.ClientException('offline');
      writes.add(request.url.path);
      return http.Response(
        jsonEncode(
          request.url.path.endsWith('/samples')
              ? {'accepted': 1}
              : {'ok': true},
        ),
        200,
      );
    });
    final state = AppState(persist: false, client: client, gateway: gateway);
    state.token = 'token';
    state.userId = 'rider1';
    state.role = 'rider';

    // Simulate a connected MERSAD device for offline synchronization.
    state.pairedDeviceId = 'connected-board';
    state.deviceLinked = true;
    state.telemetryAvailable = true;
    state.transport = 'ble';

    final trip = DeliveryTrip('trip1', 'Company', 'A', 'B', 0);
    await state.startTrip(trip);
    await state.startTrip(
      trip,
    ); // Repeated UI action must not enqueue a second start.
    gateway.phoneGps = {
      'captured_at': DateTime.now().toUtc().toIso8601String(),
      'fix_ok': true,
      'latitude': 21.5,
      'longitude': 39.2,
      'horizontal_accuracy_m': 5.0,
      'speed_mps': 0.0,
    };
    gateway.onRecord!(
      {
        'event': 'status',
        'ms': 1000,
        'boot_id': 'board1',
        'fix_ok': false,
        'pvt_age_ms': -1,
        'imu_connected': true,
        'accel_age_ms': 5,
        'gyro_age_ms': 5,
        'linear_age_ms': 5,
        'accel_mps2': [0, 0, 9.81],
        'gyro_radps': [0, 0, 0],
        'linear_accel_mps2': [0, 0, 0],
      },
      DateTime.now().toUtc(),
      5,
    );
    final finishing = state.finishTrip();
    gateway.onRecord!(
      {
        'event': 'status',
        'ms': 2000,
        'boot_id': 'board1',
        'fix_ok': false,
        'pvt_age_ms': -1,
      },
      DateTime.now().toUtc(),
      5,
    );
    await finishing;
    await Future<void>.delayed(Duration.zero);
    expect((await gateway.pending('rider1')).map((r) => r['kind']), [
      'start',
      'sample',
      'finish',
    ]);
    expect(state.activeTrip, isNull);
    expect(trip.complete, true);
    await gateway.enqueue('another-user', 'private-trip', {'x': 1});
    online = true;
    await state.flushQueue();
    expect(writes, [
      '/api/trips/trip1/start',
      '/api/trips/trip1/samples',
      '/api/trips/trip1/finish',
    ]);
    expect(await gateway.pendingCount('rider1'), 0);
    expect(await gateway.pendingCount('another-user'), 1);
    state.dispose();
  });
  test(
    'delayed account A refresh and trip detail cannot overwrite account B',
        () async {
      final heldCompanies = Completer<http.Response>();
      final heldTrip = Completer<http.Response>();
      final client = MockClient((request) async {
        final path = request.url.path;
        final oldAccount = request.headers['Authorization'] == 'Bearer token-A';
        if (oldAccount && path == '/api/companies') return heldCompanies.future;
        if (oldAccount && path == '/api/trips/private-A') {
          return heldTrip.future;
        }
        dynamic body = {'ok': true};
        if (path == '/api/auth/login') {
          body = {
            'token': 'token-B',
            'user': {
              'id': 'B',
              'role': 'manager',
              'name': 'B Manager',
              'phone': '',
              'email': 'b@example.com',
            },
          };
        } else if (path == '/api/companies') {
          body = [
            {'id': 'company-B', 'name': 'B Company', 'code': 'B-CODE'},
          ];
        } else if (path == '/api/trips') {
          body = [
            {
              'id': oldAccount ? 'private-A' : 'trip-B',
              'pickup': 'A',
              'destination': 'B',
              'distance_m': 0,
              'state': 'planned',
              'company': oldAccount ? 'A Company' : 'B Company',
            },
          ];
        } else if (path == '/api/events' || path == '/api/riders') {
          body = [];
        } else if (path == '/api/analytics') {
          body = {'trips': oldAccount ? 99 : 1};
        } else if (path == '/api/telemetry') {
          body = {'fresh': false, 'status': null};
        }
        return http.Response(jsonEncode(body), 200);
      });
      final state = AppState(
        persist: false,
        client: client,
        gateway: MemoryGateway(),
      );
      state.token = 'token-A';
      state.userId = 'A';
      state.role = 'manager';
      final oldRefresh = state.refreshWorkspace().catchError((Object _) {});
      final oldDetail = state
          .loadTrip(DeliveryTrip('private-A', 'A Company', 'A', 'B', 0))
          .catchError((Object _) {});
      await state.logout();
      expect(state.trips, isEmpty);
      expect(state.tripDetail, isEmpty);
      await state.authenticate(
        role: 'manager',
        email: 'b@example.com',
        password: 'password-B',
      );
      heldCompanies.complete(
        http.Response(
          jsonEncode([
            {'id': 'private-company-A', 'name': 'A Company', 'code': 'PRIVATE'},
          ]),
          200,
        ),
      );
      heldTrip.complete(
        http.Response(
          jsonEncode({
            'samples': [
              {'private': 'A data'},
            ],
          }),
          200,
        ),
      );
      await Future.wait([oldRefresh, oldDetail]);
      expect(state.userId, 'B');
      expect(state.token, 'token-B');
      expect(state.companyRecords.single['name'], 'B Company');
      expect(state.trips.single.id, 'trip-B');
      expect(state.analytics['trips'], 1);
      expect(state.tripDetail, isEmpty);
      expect(state.selectedTrip, isNull);
      state.dispose();
    },
  );

  test(
    'logout invalidates delayed authentication before its first await',
        () async {
      final login = Completer<http.Response>();
      final state = AppState(
        persist: false,
        gateway: MemoryGateway(),
        client: MockClient((request) => login.future),
      );
      final authentication = state
          .authenticate(
        role: 'rider',
        email: 'a@example.com',
        password: 'password-A',
      )
          .catchError((Object _) {});
      await state.logout();
      login.complete(
        http.Response(
          jsonEncode({
            'token': 'late-token',
            'user': {
              'id': 'A',
              'role': 'rider',
              'name': 'A',
              'phone': '',
              'email': 'a@example.com',
            },
          }),
          200,
        ),
      );
      await authentication;
      expect(state.token, isEmpty);
      expect(state.userId, isEmpty);
      state.dispose();
    },
  );

  test('logout preserves already accepted samples under their original queue owner', () async {
    final gateway = MemoryGateway();
    final state = AppState(
      persist: false,
      gateway: gateway,
      client: MockClient((_) async => http.Response('{"ok":true}', 200)),
    );
    state.token = 'token-A';
    state.userId = 'A';
    state.activeTrip = DeliveryTrip('trip-A', 'Company', 'A', 'B', 0);
    gateway.onRecord!(
      {'event': 'status', 'ms': 1000, 'boot_id': 'board', 'pvt_age_ms': -1},
      DateTime.now().toUtc(),
      null,
    );
    await state.logout();
    expect((await gateway.pending('A')).single['trip_id'], 'trip-A');
    expect(await gateway.pendingCount(''), 0);
    expect(state.queuedSamples, 0);
    expect(state.telemetry, isNull);
    state.dispose();
  });
  test(
    'stale or disconnected sensor data does not become a valid location',
        () {
      final state = AppState(persist: false);
      state.telemetry = {
        'status': {
          'fix_ok': true,
          'pvt_age_ms': 9999,
          'latitude': 21.5,
          'longitude': 39.2,
          'speed_mps': 12,
        },
        'fresh': false,
      };
      expect(state.gpsFixed, false);
      expect(state.speedKph, isNull);
      state.dispose();
    },
  );
  test(
    'configured trip speed limit reaches backend and survives trip parsing',
        () async {
      final client = MockClient((r) async {
        if (r.method == 'POST') {
          final body = jsonDecode(r.body);
          expect(body['speed_limit_kph'], 60);
          expect(body['capture_transport'], 'ble');
          return http.Response('{"id":"limit-trip"}', 200);
        }
        final body = switch (r.url.path) {
          '/api/trips' => [
            {
              'id': 'limit-trip',
              'company': 'Personal trip',
              'pickup': 'A',
              'destination': 'B',
              'distance_m': 0,
              'state': 'planned',
              'speed_limit_kph': 60,
            },
          ],
          '/api/analytics' => <String, dynamic>{},
          _ => [],
        };
        return http.Response(jsonEncode(body), 200);
      });
      final state =
      AppState(persist: false, client: client, gateway: MemoryGateway())
        ..token = 'test'
        ..userId = 'rider';
      final trip = await state.createTrip('A', 'B', speedLimitKph: 60);
      expect(trip.speedLimitKph, 60);
      expect(DeliveryTrip.fromJson(trip.toJson()).speedLimitKph, 60);
      state.dispose();
    },
  );
  test(
    'external fix indicator expires even when last status reports fresh PVT',
        () async {
      final gateway = MemoryGateway();
      final state = AppState(persist: false, gateway: gateway);
      gateway.onRecord!(
        {
          'event': 'status',
          'ms': 1000,
          'boot_id': 'board',
          'fix_ok': true,
          'pvt_age_ms': 50,
          'latitude': 21.5,
          'longitude': 39.2,
          'horizontal_accuracy_m': 5,
        },
        DateTime.now().toUtc().subtract(const Duration(seconds: 10)),
        5,
      );
      await Future<void>.delayed(Duration.zero);
      expect(state.externalFixed, false);
      expect(state.gpsFixed, false);
      state.dispose();
    },
  );
}

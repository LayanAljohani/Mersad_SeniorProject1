import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mersad_app/services/device/mobile_gateway.dart';
import 'package:mersad_app/features/rider/rider_page.dart';
import 'package:mersad_app/state/app_state.dart';

class _NoopQueue extends MobileGateway {
  @override
  Future<Set<String>> pendingFinishes(String user) async => {};
  @override
  Future<int> pendingCount(String user) async => 0;
  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('workspace refresh updates the running-trip distance without replacing a selected historical trip', () async {
    final state =
        AppState(
            persist: false,
            gateway: _NoopQueue(),
            client: MockClient((request) async {
              Object response = [];
              if (request.url.path.endsWith('/trips')) {
                response = [
                  {
                    'id': 'active-trip',
                    'company': 'Company',
                    'pickup': 'Start',
                    'destination': 'End',
                    'distance_m': 1250,
                    'state': 'active',
                    'rider_id': 'owner',
                  },
                ];
              }
              if (request.url.path.endsWith('/analytics')) response = {};
              return http.Response(jsonEncode(response), 200);
            }),
          )
          ..token = 'token'
          ..userId = 'owner'
          ..role = 'rider';
    final initial = DeliveryTrip(
      'active-trip',
      'Company',
      'Start',
      'End',
      0,
      status: 'active',
    );
    state.selectedTrip = state.activeTrip = initial;
    await state.refreshWorkspace();
    expect(
      state.selectedTrip!.distance,
      0,
      reason: 'The original selection is a stale snapshot.',
    );
    expect(
      displayedRiderTrip(state)!.distance,
      1.25,
      reason: 'Progress must show the newly received measurement.',
    );
    final historical = DeliveryTrip(
      'history',
      'Company',
      'Old',
      'End',
      4,
      complete: true,
      status: 'completed',
    );
    state.selectedTrip = historical;
    expect(identical(displayedRiderTrip(state), historical), isTrue);
    state.dispose();
  });
}

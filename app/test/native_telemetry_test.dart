import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mersad_app/state/app_state.dart';

import 'app_state_test.dart' show MemoryGateway;

void main() {
  test(
    'native rider cannot present backend USB readings as a Bluetooth sensor',
    () async {
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        dynamic result = request.url.path == '/api/telemetry'
            ? {
                'fresh': true,
                'status': {
                  'imu_connected': true,
                  'accel_age_ms': 0,
                  'gyro_age_ms': 0,
                },
              }
            : request.url.path == '/api/companies' ||
                  request.url.path == '/api/trips' ||
                  request.url.path == '/api/events'
            ? []
            : {};
        return http.Response(jsonEncode(result), 200);
      });
      final state =
          AppState(persist: false, client: client, gateway: MemoryGateway())
            ..token = 'token'
            ..userId = 'rider-owner'
            ..role = 'rider';
      await state.connectTelemetry();
      expect(paths, contains('/api/health'));
      expect(paths, isNot(contains('/api/telemetry')));
      expect(state.telemetryAvailable, isFalse);
      expect(state.deviceLinked, isFalse);
      expect(state.telemetry, isNull);
      expect(state.transport, isNot('usb'));
      state.dispose();
    },
  );
}

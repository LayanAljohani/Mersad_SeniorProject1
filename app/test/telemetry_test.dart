import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mersad_app/services/telemetry/telemetry_codec.dart';

void main() {
  test(
    'BLE JSON frames survive every fragment boundary and malformed frames',
    () {
      final input = utf8.encode(
        '${jsonEncode({
          'event': 'status',
          'ms': 123,
          'boot_id': 'abc',
          'accel_mps2': [1.2, -3.0, 9.81],
        })}\n${jsonEncode({'event': 'clock', 'nonce': '7', 'ms': 124})}\n',
      );
      for (var chunk = 1; chunk <= input.length; chunk++) {
        final parser = JsonLineFramer();
        final results = <Map<String, dynamic>>[];
        for (var i = 0; i < input.length; i += chunk) {
          results.addAll(
            parser.add(input.sublist(i, (i + chunk).clamp(0, input.length))),
          );
        }
        expect(results.length, 2, reason: 'chunk size $chunk');
        expect(results.first['ms'], 123);
        expect(results.last['nonce'], '7');
      }
      final parser = JsonLineFramer();
      expect(
        parser
            .add(utf8.encode('bad\n${'x' * 5000}\n{"ok":true}\n'))
            .single['ok'],
        true,
      );
      expect(parser.malformedFrames, 2);
    },
  );
  test('clock mapping uses round-trip midpoint and resets on a new boot', () {
    final clock = ClockMapper();
    final sent = DateTime.utc(2026, 11, 30, 12);
    final nonce = clock.request(sent);
    expect(
      clock.accept({
        'nonce': nonce,
        'ms': 5000,
        'boot_id': 'a',
      }, sent.add(const Duration(milliseconds: 100))),
      true,
    );
    expect(clock.uncertaintyMs, 50);
    expect(
      clock.timestamp(6000, 'a', sent.add(const Duration(seconds: 1))),
      sent.add(const Duration(milliseconds: 1050)),
    );
    final received = sent.add(const Duration(seconds: 4));
    expect(clock.timestamp(1, 'b', received), received);
    expect(clock.offsetMs, isNull);
  });
  test('millis rollover retains clock continuity', () {
    final clock = ClockMapper();
    clock.extended(0xfffffff0, 'a');
    expect(clock.extended(20, 'a'), 0x100000000 + 20);
  });
  final now = DateTime.utc(2026, 11, 30, 12);
  Map<String, dynamic> gps(
    double accuracy, {
    double lat = 21.5,
    int age = 0,
    bool fixed = true,
  }) => {
    'captured_at': now.subtract(Duration(seconds: age)).toIso8601String(),
    'fix_ok': fixed,
    'latitude': lat,
    'longitude': 39.2,
    'horizontal_accuracy_m': accuracy,
    'speed_mps': 10.0,
  };
  test(
    'GPS selection preserves original observations with quality hysteresis',
    () {
      final external = gps(10), phone = gps(8, lat: 21.6);
      expect(chooseGps(external, phone, now)?['position_source'], 'phone_gps');
      final held = chooseGps(
        external,
        phone,
        now,
        previousSource: 'external_gps',
      );
      expect(held?['position_source'], 'external_gps');
      expect(held?['latitude'], 21.5);
      final better = chooseGps(
        external,
        gps(6, lat: 21.7),
        now,
        previousSource: 'external_gps',
      );
      expect(better?['position_source'], 'phone_gps');
      expect(better?['latitude'], 21.7);
      expect(external['latitude'], 21.5);
    },
  );
  test(
    'stale, future, invalid and impossible GPS observations are rejected',
    () {
      expect(chooseGps(gps(5, age: 4), gps(5, fixed: false), now), isNull);
      expect(chooseGps(gps(5, age: -2), null, now), isNull);
      expect(chooseGps(gps(5, lat: 999), null, now), isNull);
      expect(chooseGps(gps(51), null, now), isNull);
      expect(
        chooseGps(gps(5, fixed: false), gps(9), now)?['position_source'],
        'phone_gps',
      );
    },
  );
  test('external fix freshness is independent of a USB or BLE connection', () {
    final record = externalGps({
      'fix_ok': true,
      'pvt_age_ms': 3001,
      'latitude': 21.5,
      'longitude': 39.2,
      'speed_mps': 10,
    }, now);
    expect(record['fix_ok'], false);
    expect(record['latitude'], isNull);
    expect(record['speed_mps'], isNull);
  });
  test(
    'selected speed rejects poor accuracy without changing raw observations',
    () {
      final raw = {...gps(5), 'speed_accuracy_mps': 3.0};
      expect(chooseGps(raw, null, now)?['speed_mps'], isNull);
      expect(raw['speed_mps'], 10.0);
      expect(
        chooseGps(
          gps(10),
          gps(7),
          now,
          previousSource: 'external_gps',
        )?['position_source'],
        'external_gps',
      );
      final naive = externalGps({
        'gps_time_valid': true,
        'gps_utc': '2026-11-30T12:00:00',
        'pvt_age_ms': 100,
      }, now);
      expect(naive['time_source'], 'receipt_age');
    },
  );
}

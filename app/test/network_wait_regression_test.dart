// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mersad_app/main.dart';
import 'package:mersad_app/state/app_state.dart';
import 'package:mersad_app/features/rider/rider_page.dart';
import 'package:mersad_app/services/device/mobile_gateway.dart';

class ConnectedTestGateway extends MobileGateway {
  @override
  bool bleConnected = true;
}

class SlowRefreshState extends AppState {
  SlowRefreshState()
    : super(
        persist: false,
        gateway: ConnectedTestGateway(),
        client: MockClient((_) async => http.Response('{}', 200)),
      );
  final refresh = Completer<void>();
  @override
  Future<DeliveryTrip> prepareTripRoute(DeliveryTrip trip) async {
    throw StateError('Route service unavailable');
  }

  @override
  Future<void> connectTelemetry() => refresh.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('real trip still rejects a disconnected device', () async {
    final state = AppState(persist: false);
    addTearDown(state.dispose);
    final trip = DeliveryTrip('trip-1', 'Company', 'Pickup', 'Destination', 1);
    await expectLater(state.startTrip(trip), throwsStateError);
    expect(state.activeTrip, isNull);
    expect(trip.status, 'planned');
  });

  for (final source in ['missing', 'phone']) {
    test('connected device cannot start with $source telemetry', () async {
      final state = AppState(persist: false, gateway: ConnectedTestGateway())
        ..telemetryAvailable = source != 'missing'
        ..transport = source == 'missing' ? 'ble' : 'phone';
      addTearDown(state.dispose);
      final trip = DeliveryTrip(
        'trip-1',
        'Company',
        'Pickup',
        'Destination',
        1,
      );
      await expectLater(state.startTrip(trip), throwsStateError);
      expect(state.activeTrip, isNull);
      expect(trip.status, 'planned');
    });
  }

  testWidgets(
    'trip with missing route estimates starts while telemetry refresh is pending',
    (tester) async {
      tester.view.physicalSize = const Size(440, 956);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final handle = tester.ensureSemantics();
      final state = SlowRefreshState()
        ..token = 'signed-in'
        ..userId = 'rider-1'
        ..transport = 'ble'
        ..telemetryAvailable = true
        ..selectedTrip = DeliveryTrip(
          'trip-1',
          'Company',
          'Pickup',
          'Destination',
          1,
          rawRecord: {
            'destination_latitude': 24.7,
            'destination_longitude': 46.7,
          },
        );
      expect(state.selectedTrip!.hasDestinationCoordinates, isTrue);
      expect(state.selectedTrip!.estimatedDistanceM, isNull);
      expect(state.selectedTrip!.estimatedDurationS, isNull);
      expect(state.previewMode, isFalse);
      expect(state.demoDevice, isNull);
      await tester.pumpWidget(
        MersadApp(state: state, initialLocation: '/rider/trip-details'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.bySemanticsLabel('Start Trip'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final router = GoRouter.of(tester.element(find.byType(RiderPage).first));
      expect(state.activeTrip?.status, 'active');
      expect(state.refresh.isCompleted, isFalse);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/rider/trip-in-progress',
      );
      state.refresh.complete();
      await tester.pumpWidget(const SizedBox());
      state.dispose();
      handle.dispose();
    },
  );
}

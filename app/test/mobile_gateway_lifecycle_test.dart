import 'dart:async';
import 'dart:convert';

import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mersad_app/services/device/mobile_gateway_native.dart';

class BleSession {
  BleSession(this.id);
  final String id;
  final connection = StreamController<ConnectionStateUpdate>(
    onCancel: () => Future<void>.delayed(Duration.zero),
  );
  final notifications = StreamController<List<int>>(
    onCancel: () => Future<void>.delayed(Duration.zero),
  );
  void connected() => connection.add(
    ConnectionStateUpdate(
      deviceId: id,
      connectionState: DeviceConnectionState.connected,
      failure: null,
    ),
  );
  void status() => notifications.add(
    utf8.encode(
      '${jsonEncode({'event': 'status', 'ms': 1000, 'boot_id': 'board'})}\n',
    ),
  );
}

class FakeBle implements FlutterReactiveBle {
  final sessions = <BleSession>[];
  final writes = <String>[];
  int scanCalls = 0;
  int statusChecks = 0;
  @override
  Stream<BleStatus> get statusStream {
    statusChecks++;
    return Stream.value(BleStatus.ready);
  }

  @override
  Stream<DiscoveredDevice> scanForDevices({
    required List<Uuid> withServices,
    ScanMode scanMode = ScanMode.balanced,
    bool requireLocationServicesEnabled = true,
  }) {
    scanCalls++;
    return StreamController<DiscoveredDevice>(
      onCancel: () => Future<void>.delayed(Duration.zero),
    ).stream;
  }

  Completer<void>? writeGate;
  @override
  Stream<ConnectionStateUpdate> connectToDevice({
    required String id,
    Map<Uuid, List<Uuid>>? servicesWithCharacteristicsToDiscover,
    Duration? connectionTimeout,
  }) {
    final session = BleSession(id);
    sessions.add(session);
    return session.connection.stream;
  }

  @override
  Stream<List<int>> subscribeToCharacteristic(QualifiedCharacteristic c) =>
      sessions.lastWhere((s) => s.id == c.deviceId).notifications.stream;
  @override
  Future<void> writeCharacteristicWithResponse(
    QualifiedCharacteristic c, {
    required List<int> value,
  }) async {
    writes.add(c.deviceId);
    await writeGate?.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class SupportedGateway extends MobileGateway {
  SupportedGateway(FakeBle radio) : super(ble: radio);
  @override
  bool get supported => true;
}

Future<void> completeWithPump(WidgetTester tester, Future<void> future) async {
  var done = false;
  Object? failure;
  future.then(
    (_) => done = true,
    onError: (Object e) {
      failure = e;
      done = true;
    },
  );
  for (var i = 0; i < 10 && !done; i++) {
    await tester.pump(const Duration(milliseconds: 1));
  }
  expect(done, true, reason: 'BLE cleanup must complete while pumping futures');
  if (failure != null) throw failure!;
}

void main() {
  testWidgets('connected discovery and selection preserve live acquisition', (
    tester,
  ) async {
    final radio = FakeBle();
    final gateway = SupportedGateway(radio);
    var records = 0;
    gateway.onRecord = (_, _, _) => records++;
    var ready = false;
    final connecting = gateway.connect('A').then((_) => ready = true);
    await tester.pump();
    final session = radio.sessions.single;
    session.connected();
    await tester.pump();
    expect(await gateway.scan(), [
      {'id': 'A', 'name': 'MERSAD-ESP32', 'connected': true},
    ]);
    var reselectedReady = false;
    final reselected = gateway.connect('A').then((_) => reselectedReady = true);
    await tester.pump();
    expect(ready, false);
    expect(reselectedReady, false, reason: 'Reselect must still await pairing');
    session.status();
    await tester.pump();
    await connecting;
    await reselected;
    await gateway.connect('A');
    expect(await gateway.scan(), [
      {'id': 'A', 'name': 'MERSAD-ESP32', 'connected': true},
    ]);
    expect(radio.scanCalls, 0);
    expect(radio.statusChecks, 0);
    expect(radio.sessions, hasLength(1));
    expect(session.notifications.hasListener, true);
    session.status();
    await tester.pump();
    expect(records, 2, reason: 'Original notification stream stays active');
    await completeWithPump(tester, gateway.dispose());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('disconnected remembered device is not a connected scan result', (
    tester,
  ) async {
    final radio = FakeBle();
    final gateway = SupportedGateway(radio);
    final connecting = gateway.connect('A');
    await tester.pump();
    final session = radio.sessions.single;
    session.connected();
    await tester.pump();
    session.status();
    await tester.pump();
    await connecting;
    session.connection.add(
      ConnectionStateUpdate(
        deviceId: 'A',
        connectionState: DeviceConnectionState.disconnected,
        failure: null,
      ),
    );
    await tester.pump();
    expect(gateway.connectedDeviceId, isNull);
    List<Map<String, dynamic>>? found;
    final scanning = gateway.scan().then((result) => found = result);
    for (var i = 0; i < 100 && found == null; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(found, isNotNull, reason: 'Advertisement scan finishes after 7 s');
    await scanning;
    expect(found, isEmpty);
    expect(radio.scanCalls, 1);
    expect(gateway.bleConnected, false);
    expect(gateway.connectedDeviceId, isNull);
    // Automatic reconnect may be pending, but is not evidence of a connection.
    await completeWithPump(tester, gateway.dispose());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('connection waits for valid device data before reporting ready', (
    tester,
  ) async {
    final radio = FakeBle();
    final gateway = MobileGateway(ble: radio);
    var ready = false;
    final connecting = gateway.connect('A').then((_) => ready = true);
    await tester.pump();
    radio.sessions.single.connected();
    await tester.pump();
    expect(ready, false);
    radio.sessions.single.notifications.add(utf8.encode('{"event":"other"}\n'));
    await tester.pump();
    expect(ready, false);
    radio.sessions.single.status();
    await tester.pump();
    await connecting;
    expect(ready, true);
    await completeWithPump(tester, gateway.dispose());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('disconnect during delayed sync cannot recreate work', (
    tester,
  ) async {
    final radio = FakeBle();
    final gateway = MobileGateway(ble: radio);
    Object? error;
    final connecting = gateway.connect('A').catchError((Object e) {
      error = e;
    });
    await tester.pump();
    radio.sessions.single.connected();
    await tester.pump();
    await completeWithPump(tester, gateway.disconnect());
    await tester.pump(const Duration(seconds: 61));
    await connecting;
    expect(error, isA<StateError>());
    expect(radio.writes, isEmpty);
    expect(radio.sessions, hasLength(1));
    expect(gateway.bleConnected, false);
    expect(gateway.bleMessage, 'Bluetooth disconnected');
    await completeWithPump(tester, gateway.dispose());
  });

  testWidgets('new connection ignores old callbacks and clock chunks', (
    tester,
  ) async {
    final radio = FakeBle();
    final gateway = MobileGateway(ble: radio);
    var records = 0;
    gateway.onRecord = (_, _, _) => records++;
    Object? oldError;
    final old = gateway.connect('A').catchError((Object e) {
      oldError = e;
    });
    await tester.pump();
    final oldSession = radio.sessions.single;
    oldSession.connected();
    await tester.pump();
    final current = gateway.connect('B');
    for (var i = 0; i < 10 && radio.sessions.length < 2; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(radio.sessions, hasLength(2));
    oldSession.status();
    oldSession.connected();
    final newSession = radio.sessions.last;
    newSession.connected();
    await tester.pump();
    newSession.status();
    await tester.pump();
    await old;
    await current;
    await tester.pump(const Duration(milliseconds: 500));
    expect(oldError, isA<StateError>());
    expect(records, 1);
    expect(radio.writes, isNotEmpty);
    expect(radio.writes.every((id) => id == 'B'), true);
    await completeWithPump(tester, gateway.dispose());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('disconnect stops a fragmented sync after its in-flight write', (
    tester,
  ) async {
    final radio = FakeBle()..writeGate = Completer<void>();
    final gateway = MobileGateway(ble: radio);
    final connecting = gateway.connect('A');
    await tester.pump();
    radio.sessions.single.connected();
    await tester.pump();
    radio.sessions.single.status();
    await tester.pump();
    await connecting;
    await tester.pump(const Duration(milliseconds: 500));
    expect(radio.writes, hasLength(1));
    await completeWithPump(tester, gateway.disconnect());
    radio.writeGate!.complete();
    await tester.pump(const Duration(seconds: 61));
    expect(radio.writes, hasLength(1));
    await completeWithPump(tester, gateway.dispose());
  });

  for (final failure in ['error', 'done']) {
    testWidgets(
      'notification $failure closes the session and reconnects once',
      (tester) async {
        final radio = FakeBle();
        final gateway = MobileGateway(ble: radio);
        final connecting = gateway.connect('A');
        await tester.pump();
        radio.sessions.single.connected();
        await tester.pump();
        radio.sessions.single.status();
        await tester.pump();
        await connecting;
        if (failure == 'error') {
          radio.sessions.single.notifications.addError(
            StateError('encryption failed'),
          );
        } else {
          await completeWithPump(
            tester,
            radio.sessions.single.notifications.close(),
          );
        }
        await tester.pump();
        expect(gateway.bleConnected, false);
        await tester.pump(const Duration(seconds: 4));
        expect(radio.sessions, hasLength(2));
        await completeWithPump(tester, gateway.dispose());
        await tester.pump(const Duration(seconds: 30));
        expect(radio.sessions, hasLength(2));
      },
    );
  }

  testWidgets('readiness timeout and disposal leave no reconnect running', (
    tester,
  ) async {
    final radio = FakeBle();
    final gateway = MobileGateway(ble: radio);
    Object? error;
    final connecting = gateway.connect('A').catchError((Object e) {
      error = e;
    });
    await tester.pump();
    radio.sessions.single.connected();
    await tester.pump();
    await tester.pump(const Duration(seconds: 20));
    await connecting;
    expect(error, isA<TimeoutException>());
    expect(gateway.bleConnected, false);
    await completeWithPump(tester, gateway.dispose());
    await tester.pump(const Duration(seconds: 60));
    expect(radio.sessions, hasLength(1));
    await expectLater(gateway.connect('B'), throwsStateError);
  });
}

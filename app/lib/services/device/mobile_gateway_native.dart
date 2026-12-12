import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../telemetry/telemetry_codec.dart';

class MobileGateway {
  MobileGateway({FlutterReactiveBle? ble}) {
    _ble = ble;
  }
  bool get supported => Platform.isIOS || Platform.isAndroid;
  bool bleConnected = false;
  String? get connectedDeviceId => bleConnected ? _wantedDevice : null;
  Map<String, dynamic>? phoneGps;
  String bleMessage = 'Bluetooth disconnected',
      locationMessage = 'Phone GPS is off';
  void Function(Map<String, dynamic>, DateTime, double?)? onRecord;
  void Function()? onChanged;
  FlutterReactiveBle? _ble;
  StreamSubscription<ConnectionStateUpdate>? _connection;
  StreamSubscription<List<int>>? _notifications;
  StreamSubscription<Position>? _location;
  Timer? _syncTimer, _phoneTimer, _reconnectTimer;
  String? _wantedDevice;
  bool _manualDisconnect = true;
  int _retries = 0, _generation = 0;
  bool _disposed = false;
  Completer<void>? _ready;
  QualifiedCharacteristic? _rx;
  JsonLineFramer _framer = JsonLineFramer();
  ClockMapper _clock = ClockMapper();
  DateTime? _lastBle;
  final DateTime _phoneStart = DateTime.now().toUtc();
  Database? _database;
  Future<Database>? _opening;
  static final service = Uuid.parse('6e400001-b5a3-f393-e0a9-e50e24dcca9e');
  static final rx = Uuid.parse('6e400002-b5a3-f393-e0a9-e50e24dcca9e');
  static final tx = Uuid.parse('6e400003-b5a3-f393-e0a9-e50e24dcca9e');
  FlutterReactiveBle get ble => _ble ??= FlutterReactiveBle();
  List<Map<String, dynamic>>? _connectedScanResult() {
    final id = connectedDeviceId;
    if (id == null) return null;
    return [
      {'id': id, 'name': 'MERSAD-ESP32', 'connected': true},
    ];
  }

  Future<List<Map<String, dynamic>>> scan() async {
    if (_disposed) throw StateError('Gateway is closed');
    // Connected peripherals may stop advertising. Reuse the actual session;
    // scanning must never interrupt telemetry or mistake a remembered ID for it.
    final connected = _connectedScanResult();
    if (connected != null) return connected;
    if (!supported) {
      throw StateError('Bluetooth requires the iPhone or Android app');
    }
    bleMessage = 'Scanning for MERSAD devices…';
    onChanged?.call();
    final ready = await ble.statusStream
        .firstWhere(
          (s) =>
      s == BleStatus.ready ||
          s == BleStatus.unauthorized ||
          s == BleStatus.poweredOff,
    )
        .timeout(const Duration(seconds: 15));
    if (_disposed) throw StateError('Gateway is closed');
    final connectedAfterStatus = _connectedScanResult();
    if (connectedAfterStatus != null) return connectedAfterStatus;
    if (ready != BleStatus.ready) {
      bleMessage = ready == BleStatus.poweredOff
          ? 'Turn Bluetooth on'
          : 'Allow Bluetooth access in Settings';
      onChanged?.call();
      throw StateError(bleMessage);
    }
    final found = <String, Map<String, dynamic>>{};
    final sub = ble
        .scanForDevices(withServices: [service], scanMode: ScanMode.lowLatency)
        .listen(
          (d) {
        if (_disposed) return;
        found[d.id] = {
          'id': d.id,
          'name': d.name.isEmpty ? 'MERSAD-ESP32' : d.name,
          'rssi': d.rssi,
        };
      },
      onError: (Object e) {
        bleMessage = e.toString();
      },
    );
    await Future<void>.delayed(const Duration(seconds: 7));
    await sub.cancel();
    if (_disposed) throw StateError('Gateway is closed');
    final connectedAfterScan = _connectedScanResult();
    if (connectedAfterScan != null) return connectedAfterScan;
    bleMessage = found.isEmpty
        ? 'No MERSAD device found'
        : 'Select your MERSAD device';
    onChanged?.call();
    return found.values.toList();
  }

  bool _current(int generation) => !_disposed && generation == _generation;

  Future<void> connect(String id) async {
    if (_disposed) throw StateError('Gateway is closed');
    if (connectedDeviceId == id) {
      // Pairing may still be awaiting its first valid notification. Share that
      // readiness result without resetting the clock, subscription, or timers.
      await _ready?.future;
      return;
    }
    _retries = 0;
    await _connect(id);
  }

  Future<void> _connect(String id) async {
    if (_disposed) throw StateError('Gateway is closed');
    // disconnect invalidates the old generation synchronously, before cancellation.
    final cleanup = disconnect();
    final generation = _generation;
    await cleanup;
    if (!_current(generation)) throw StateError('Connection superseded');
    _wantedDevice = id;
    _manualDisconnect = false;
    _framer = JsonLineFramer();
    _clock = ClockMapper();
    final completed = Completer<void>();
    _ready = completed;
    bleMessage = 'Connecting…';
    onChanged?.call();
    try {
      final connection = ble
          .connectToDevice(
        id: id,
        servicesWithCharacteristicsToDiscover: {
          service: [rx, tx],
        },
        connectionTimeout: const Duration(seconds: 15),
      )
          .listen(
            (update) {
          if (!_current(generation)) return;
          if (update.connectionState == DeviceConnectionState.connected) {
            if (_rx != null) return;
            // Install session resources synchronously. A delayed pairing/sync
            // operation must never recreate a timer after disconnect.
            bleConnected = true;
            bleMessage = 'Pairing; waiting for device data…';
            _rx = QualifiedCharacteristic(
              deviceId: id,
              serviceId: service,
              characteristicId: rx,
            );
            final notify = QualifiedCharacteristic(
              deviceId: id,
              serviceId: service,
              characteristicId: tx,
            );
            final notifications = ble
                .subscribeToCharacteristic(notify)
                .listen(
                  (bytes) {
                if (!_current(generation)) return;
                final received = DateTime.now().toUtc();
                for (final r in _framer.add(bytes)) {
                  if (!_current(generation)) return;
                  if (r['event'] == 'clock') {
                    if (_clock.accept(r, received)) {
                      _markReady(generation, completed);
                    }
                    continue;
                  }
                  if (r['event'] != 'status' ||
                      r['ms'] is! num ||
                      r['boot_id'] is! String) {
                    continue;
                  }
                  _lastBle = received;
                  final capture = _clock.timestamp(
                    (r['ms'] as num).toInt(),
                    r['boot_id'] as String,
                    received,
                  );
                  _markReady(generation, completed);
                  onRecord?.call(r, capture, _clock.uncertaintyMs);
                }
              },
              onError: (Object e) {
                _failSession(
                  generation,
                  'Bluetooth data interrupted',
                  e,
                );
              },
              onDone: () {
                _failSession(
                  generation,
                  'Bluetooth data stream closed',
                );
              },
            );
            if (!_current(generation)) {
              unawaited(notifications.cancel());
              return;
            }
            _notifications = notifications;
            _syncTimer?.cancel();
            _syncTimer = Timer.periodic(const Duration(seconds: 60), (_) {
              if (_current(generation)) {
                unawaited(_sync(generation).catchError((Object _) {}));
              }
            });
            unawaited(_initialSync(generation));
            onChanged?.call();
          } else if (update.connectionState ==
              DeviceConnectionState.disconnected) {
            _failSession(generation, 'Device disconnected');
          }
        },
        onError: (Object e) {
          _failSession(generation, 'Bluetooth connection failed', e);
        },
        onDone: () {
          _failSession(generation, 'Bluetooth connection closed');
        },
      );
      if (!_current(generation)) {
        unawaited(connection.cancel());
      } else {
        _connection = connection;
      }
      // Bonding consent and encrypted notification delivery are part of readiness.
      // 45s instead of 20s: the first connection shows the iPhone's
      // "Bluetooth Pairing Request" and the ESP32 needs time to send its first
      // data, so 20s often ran out on the first try.
      await completed.future.timeout(const Duration(seconds: 45));
      if (!_current(generation)) throw StateError('Connection superseded');
    } catch (e) {
      if (_current(generation)) {
        await _closeSession(
          manual: false,
          reconnect: true,
          message: 'Device data unavailable; reconnecting…',
        );
      }
      if (e is TimeoutException) {
        throw StateError(
          'The device did not send data in time. Make sure it is on and near the phone, then tap Connect again.',
        );
      }
      rethrow;
    }
  }

  void _markReady(int generation, Completer<void> completed) {
    if (!_current(generation)) return;
    bleMessage = 'MERSAD device connected';
    if (!completed.isCompleted) completed.complete();
  }

  void _failSession(int generation, String message, [Object? error]) {
    if (!_current(generation)) return;
    unawaited(
      _closeSession(
        manual: false,
        reconnect: true,
        message: '$message — phone GPS recording continues',
        error: error ?? StateError(message),
      ),
    );
  }

  Future<void> _initialSync(int generation) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!_current(generation)) return;
    try {
      await _sync(generation);
    } catch (_) {
      if (_current(generation)) {
        bleMessage = 'Connected; waiting for clock synchronization';
        onChanged?.call();
      }
    }
  }

  void _scheduleReconnect(int generation) {
    final id = _wantedDevice;
    if (!_current(generation) || _manualDisconnect || id == null) return;
    _reconnectTimer?.cancel();
    if (_retries >= 5) {
      bleMessage =
      'Device unavailable. Tap Find Bluetooth Device to reconnect.';
      onChanged?.call();
      return;
    }
    _retries++;
    _reconnectTimer = Timer(const Duration(seconds: 4), () {
      if (!_current(generation) || _manualDisconnect) return;
      // _connect owns its failure cleanup and schedules at most one retry.
      unawaited(_connect(id).catchError((Object _) {}));
    });
  }

  Future<void> _sync(int generation) async {
    final characteristic = _rx;
    if (!_current(generation) || characteristic == null || !bleConnected) {
      return;
    }
    final nonce = _clock.request(DateTime.now().toUtc());
    final bytes = utf8.encode(
      '${jsonEncode({'cmd': 'sync', 'nonce': nonce})}\n',
    );
    // Writes may use the default 20-byte payload before MTU negotiation.
    for (var i = 0; i < bytes.length; i += 20) {
      if (!_current(generation) || !bleConnected) return;
      await ble.writeCharacteristicWithResponse(
        characteristic,
        value: bytes.sublist(i, (i + 20).clamp(0, bytes.length)),
      );
    }
  }

  Future<void> startLocation({bool background = false}) async {
    if (!supported) throw StateError('Phone location requires the mobile app');
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('Enable Location Services on the phone');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      locationMessage = 'Location permission is required';
      onChanged?.call();
      throw StateError(locationMessage);
    }
    await _location?.cancel();
    final LocationSettings settings = Platform.isIOS
        ? AppleSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
      activityType: ActivityType.automotiveNavigation,
      pauseLocationUpdatesAutomatically: false,
      showBackgroundLocationIndicator: background,
      allowBackgroundLocationUpdates: background,
    )
        : const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
    );
    _location = Geolocator.getPositionStream(locationSettings: settings).listen(
          (p) {
        phoneGps = {
          'captured_at': p.timestamp.toUtc().toIso8601String(),
          'time_source': 'phone',
          'fix_ok': p.accuracy.isFinite && p.accuracy >= 0,
          'latitude': p.latitude,
          'longitude': p.longitude,
          'horizontal_accuracy_m': p.accuracy,
          'speed_mps': p.speed >= 0 ? p.speed : null,
          'speed_accuracy_mps': p.speedAccuracy > 0 ? p.speedAccuracy : null,
        };
        locationMessage = 'Phone GPS active';
        onChanged?.call();
      },
      onError: (Object e) {
        locationMessage = 'Phone GPS unavailable: $e';
        phoneGps = null;
        onChanged?.call();
      },
    );
    _phoneTimer?.cancel();
    _phoneTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = DateTime.now().toUtc();
      if (_lastBle == null || now.difference(_lastBle!).inSeconds >= 3) {
        onRecord?.call(
          {
            'event': 'status',
            'ms': now.difference(_phoneStart).inMilliseconds,
            'boot_id': 'phone-${_phoneStart.millisecondsSinceEpoch}',
            'fix_ok': false,
            'pvt_age_ms': -1,
            'imu_connected': false,
            'gps_connected': false,
            'accel_age_ms': -1,
            'gyro_age_ms': -1,
            'linear_age_ms': -1,
          },
          now,
          0,
        );
      }
    });
    locationMessage = 'Waiting for phone GPS';
    onChanged?.call();
  }

  Future<void> stopLocation() async {
    await _location?.cancel();
    _location = null;
    _phoneTimer?.cancel();
    phoneGps = null;
    locationMessage = 'Phone GPS is off';
    onChanged?.call();
  }

  Future<void> disconnect() => _closeSession(
    manual: true,
    reconnect: false,
    message: 'Bluetooth disconnected',
  );

  Future<void> _closeSession({
    required bool manual,
    required bool reconnect,
    required String message,
    Object? error,
  }) async {
    final generation = ++_generation;
    // Detach old resources before the first await: their callbacks are now stale.
    final notifications = _notifications, connection = _connection;
    final ready = _ready;
    _notifications = null;
    _connection = null;
    _ready = null;
    _rx = null;
    _manualDisconnect = manual;
    if (manual) _wantedDevice = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _syncTimer?.cancel();
    _syncTimer = null;
    bleConnected = false;
    _lastBle = null;
    bleMessage = message;
    if (ready != null && !ready.isCompleted) {
      ready.completeError(error ?? StateError('Connection cancelled'));
    }
    onChanged?.call();
    try {
      await notifications?.cancel();
    } catch (_) {}
    try {
      await connection?.cancel();
    } catch (_) {}
    if (_current(generation) && reconnect) _scheduleReconnect(generation);
  }

  Future<Database> _db() async {
    if (_database != null) return _database!;
    return _opening ??= () async {
      final directory = await getDatabasesPath();
      _database = await openDatabase(
        path.join(directory, 'mersad_pending.sqlite3'),
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE pending(id INTEGER PRIMARY KEY AUTOINCREMENT,user_id TEXT NOT NULL,trip_id TEXT NOT NULL,kind TEXT NOT NULL,payload TEXT NOT NULL)',
          );
          await db.execute('CREATE INDEX pending_owner ON pending(user_id,id)');
        },
      );
      return _database!;
    }();
  }

  Future<void> enqueue(
      String user,
      String trip,
      Map<String, dynamic> payload, {
        String kind = 'sample',
      }) async {
    if (!supported) return;
    await (await _db()).insert('pending', {
      'user_id': user,
      'trip_id': trip,
      'kind': kind,
      'payload': jsonEncode(payload),
    });
  }

  Future<List<Map<String, dynamic>>> pending(String user) async => supported
      ? (await (await _db()).query(
    'pending',
    where: 'user_id=?',
    whereArgs: [user],
    orderBy: 'id',
    limit: 100,
  ))
      .map((r) => {...r, 'body': jsonDecode(r['payload'] as String)})
      .toList()
      : [];
  Future<void> acknowledge(List<int> ids) async {
    if (ids.isEmpty || !supported) return;
    await (await _db()).delete(
      'pending',
      where: 'id IN (${List.filled(ids.length, '?').join(',')})',
      whereArgs: ids,
    );
  }

  Future<int> pendingCount(String user) async => supported
      ? Sqflite.firstIntValue(
    await (await _db()).rawQuery(
      'SELECT COUNT(*) FROM pending WHERE user_id=?',
      [user],
    ),
  ) ??
      0
      : 0;
  Future<Set<String>> pendingFinishes(String user) async => supported
      ? (await (await _db()).query(
    'pending',
    columns: ['trip_id'],
    where: 'user_id=? AND kind=?',
    whereArgs: [user, 'finish'],
  )).map((r) => r['trip_id'] as String).toSet()
      : {};
  Future<void> dispose() async {
    _disposed = true;
    await disconnect();
    await stopLocation();
    await _database?.close();
  }
}

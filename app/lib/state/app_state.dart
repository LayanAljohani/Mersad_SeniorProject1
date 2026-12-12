import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../services/device/mobile_gateway.dart';
import '../features/authentication/biometric_store.dart';
import '../services/telemetry/telemetry_codec.dart';
import '../models/delivery_trip.dart';

export '../models/delivery_trip.dart';

part '../services/api/api_requests.dart';
part '../services/api/report_requests.dart';
part '../services/storage/session_storage.dart';
part '../features/authentication/auth_operations.dart';
part 'workspace_refresh.dart';
part '../features/trips/trip_operations.dart';
part '../features/company/company_operations.dart';
part '../features/profile/profile_operations.dart';
part '../services/telemetry/telemetry_operations.dart';
part '../services/storage/telemetry_sync.dart';
part '../services/device/device_operations.dart';
part '../services/api/api_errors_and_constants.dart';


class AppState extends ChangeNotifier {
  void _publishStateUpdate() => notifyListeners();
  AppState({this.persist = true, http.Client? client, MobileGateway? gateway})
      : _client = client ?? http.Client(),
        gateway = gateway ?? MobileGateway() {
    this.gateway.onRecord = (record, capture, uncertainty) {
      final acceptedTrip = _acceptRecording ? activeTrip : null;
      final acceptedUser = userId;
      final acceptedEpoch = _sessionEpoch;
      final acceptedPreview = previewMode;
      final phoneReading = this.gateway.phoneGps == null
          ? null
          : Map<String, dynamic>.from(this.gateway.phoneGps!);
      _recording = _recording
          .then(
            (_) => _receiveMobile(
          record,
          capture,
          uncertainty,
          acceptedTrip,
          acceptedUser,
          phoneReading,
          acceptedEpoch,
          acceptedPreview,
        ),
      )
          .catchError((Object e) {
        if (!_currentSession(acceptedEpoch)) return;
        lastError = 'Recording error: ${readableError(e)}';
        if (!_disposed) notifyListeners();
      });
    };
    this.gateway.onChanged = () {
      _selectPosition();
      if (!_disposed) notifyListeners();
    };
  }
  final bool persist;
  final MobileGateway gateway;
  Future<void> _recording = Future.value();
  bool _flushing = false, _acceptRecording = true;
  int _sessionEpoch = 0, _tripDetailRequest = 0;
  bool _currentSession(int epoch) => !_disposed && epoch == _sessionEpoch;
  int queuedSamples = 0;
  bool rememberSession = true;
  Map<String, String> riderRegistrationDraft = {};
  bool _enrollBiometricAfterPassword = false;
  String _biometricDeviceId =
      'mersad-ios-${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';
  String serverUrl = apiBase;
  String transport = 'usb';
  String? pairedDeviceId;

  /// Sample motorcycles listed on Connect Device, so the flow can be shown
  /// without a real MERSAD device nearby.
  static const demoMotorcycles = [
    {'id': 'MC-0412', 'name': 'Motorcycle MC-0412', 'device': 'ESP32-4C1A'},
    {'id': 'MC-0587', 'name': 'Motorcycle MC-0587', 'device': 'ESP32-9B27'},
    {'id': 'MC-0733', 'name': 'Motorcycle MC-0733', 'device': 'ESP32-E310'},
  ];

  /// The sample motorcycle the rider connected to, if any.
  Map<String, String>? demoDevice;

  Future<void> connectDemoDevice(String id) async {
    demoDevice = Map.of(demoMotorcycles.firstWhere((d) => d['id'] == id));
    if (!_disposed) notifyListeners();
    await save();
  }
  DateTime? _lastMobileReceipt, _latestCapture;
  Map<String, dynamic>? position;
  String? _positionSource;
  Map<String, dynamic>? get phoneGps => gateway.phoneGps;
  bool get externalFixed {
    final status = deviceStatus, captured = _latestCapture;
    if (!telemetryAvailable || status == null || captured == null) return false;
    final reading = externalGps(status, captured);
    final at = DateTime.tryParse(reading['captured_at'] as String);
    if (at == null || reading['fix_ok'] != true) return false;
    final age = DateTime.now().toUtc().difference(at).inMilliseconds;
    return age >= -1000 && age <= 3000;
  }

  final http.Client _client;
  String riderName = 'Ahmed Al-Harbi',
      phone = '+966 50 123 4567',
      email = 'ahmed@example.com',
      companyName = 'Delivery Company';
  String? nationalId, drivingLicense, commercialRegistration, publicRiderId;
  String companyStatus = 'approved';
  String? accountCreatedAt, avatarBase64;
  bool get companyPending => role == 'manager' && companyStatus != 'approved';
  String role = 'rider',
      token = '',
      userId = '',
      companyFilter = 'All',
      companyCode = 'MRS-JED-4821';
  bool previewMode = false,
      notifications = true,
      deviceLinked = false,
      telemetryAvailable = false,
      serverAvailable = false;
  String telemetryMessage = 'Not connected', lastError = '';
  final companies = <String>['HungerStation', 'Jahez', 'Keeta'];
  List<Map<String, dynamic>> companyRecords = [], events = [], riders = [];
  Map<String, dynamic> analytics = {}, tripDetail = {};
  Map<String, dynamic>? selectedEntity;
  List<DeliveryTrip> _serverTrips = [];
  final _previewTrips = [
    DeliveryTrip('HS-T0582', 'HungerStation', 'Al-Rawdah', 'Al-Hamra', 6.3),
    DeliveryTrip('JZ-T0321', 'Jahez', 'Al-Balad', 'Al-Safa', 8.1),
    DeliveryTrip('KT-T0148', 'Keeta', 'Al-Naseem', 'Al-Rawdah', 5.2),
    DeliveryTrip(
      'HS-T0579',
      'HungerStation',
      'Al-Salamah',
      'Al-Zahra',
      7.4,
      complete: true,
      status: 'completed',
    ),
  ];
  List<DeliveryTrip> get trips => previewMode ? _previewTrips : _serverTrips;
  DeliveryTrip? activeTrip, selectedTrip;
  DateTime? tripStarted;
  Map<String, dynamic>? telemetry;
  Timer? _poll;
  bool _polling = false, _disposed = false;
  static const apiBase = String.fromEnvironment(
    'API_BASE',
    defaultValue: 'http://127.0.0.1:8765',
  );
  Map<String, String> get headers => {
    'Content-Type': 'application/json',
    if (token.isNotEmpty) 'Authorization': 'Bearer $token',
  };
  Future<dynamic> api(
      String path, {
        String method = 'GET',
        Object? body,
        // 30s instead of 10s: a sleeping or slow server needs longer to
        // answer the first request (that was the TimeoutException at login).
        Duration timeout = const Duration(seconds: 30),
      }) => _StateApiParts(this)._featureApi(path, method: method, body: body, timeout: timeout);

  Future<List<int>> exportReport({
    required String reportType,
    required String format,
    String period = 'last7',
    String? companyId,
    String? riderId,
    String? eventType,
  }) => _StateReportParts(this)._featureExportReport(reportType: reportType, format: format, period: period, companyId: companyId, riderId: riderId, eventType: eventType);

  Future<void> load() => _StateStorageParts(this)._featureLoad();

  void _user(dynamic data) => _StateAuthParts(this)._featureUser(data);

  Future<void> save() => _StateStorageParts(this)._featureSave();

  Future<void> authenticate({
    required String role,
    required String email,
    required String password,
    String? name,
    String phone = '',
    String? nationalId,
    String? drivingLicense,
    String? commercialRegistration,
    String? companyName,
    String? companyCode,
    bool remember = true,
  }) => _StateAuthParts(this)._featureAuthenticate(role: role, email: email, password: password, name: name, phone: phone, nationalId: nationalId, drivingLicense: drivingLicense, commercialRegistration: commercialRegistration, companyName: companyName, companyCode: companyCode, remember: remember);

  String get _biometricIssuer => serverUrl.replaceFirst(RegExp(r'/+$'), '');
  Future<void> signInBiometric({String? identifier}) => _StateAuthParts(this)._featureSignInBiometric(identifier: identifier);

  Future<void> _enrollBiometric(String password, int epoch) => _StateAuthParts(this)._featureEnrollBiometric(password, epoch);

  Future<void> logout() => _StateAuthParts(this)._featureLogout();

  Future<void> refreshWorkspace() => _StateWorkspaceParts(this)._featureRefreshWorkspace();

  Future<DeliveryTrip> createTrip(
      String pickup,
      String destination, {
        String? companyId,
        double? speedLimitKph,
        double? destinationLatitude,
        double? destinationLongitude,
      }) => _StateTripParts(this)._featureCreateTrip(pickup, destination, companyId: companyId, speedLimitKph: speedLimitKph, destinationLatitude: destinationLatitude, destinationLongitude: destinationLongitude);

  // Prepare the route from a fresh real GPS fix, before starting the trip.
  // Called by the rider details screen; never generates simulated locations.
  Future<DeliveryTrip> prepareTripRoute(DeliveryTrip trip) => _StateTripParts(this)._featurePrepareTripRoute(trip);

  Future<void> startTrip(DeliveryTrip trip) => _StateTripParts(this)._featureStartTrip(trip);

  Future<void> finishTrip() => _StateTripParts(this)._featureFinishTrip();

  Future<String?> linkCompany(String code) => _StateCompanyParts(this)._featureLinkCompany(code);

  Future<void> refreshCompanyStatus() => _StateCompanyParts(this)._featureRefreshCompanyStatus();

  /// Changes the signed-in user's password. The server checks the current
  /// password, signs out the account's other devices and drops biometric
  /// sign-in, which must be set up again with the new password.
  Future<void> changePassword(String current, String next) => _StateAuthParts(this)._featureChangePassword(current, next);

  Future<void> updateProfile({
    String? name,
    String? phone,
    String? email,
    String? commercialRegistration,
    String? photoBase64,
  }) => _StateProfileParts(this)._featureUpdateProfile(name: name, phone: phone, email: email, commercialRegistration: commercialRegistration, photoBase64: photoBase64);

  Future<void> loadTrip(DeliveryTrip trip) => _StateTripParts(this)._featureLoadTrip(trip);

  Future<void> connectTelemetry() => _StateTelemetryParts(this)._featureConnectTelemetry();

  Future<void> _fetchTelemetry() => _StateTelemetryParts(this)._featureFetchTelemetry();

  void _selectPosition() => _StateTelemetryParts(this)._featureSelectPosition();

  Future<void> _receiveMobile(
      Map<String, dynamic> r,
      DateTime capture,
      double? uncertainty,
      DeliveryTrip? acceptedTrip,
      String acceptedUser,
      Map<String, dynamic>? phoneReading,
      int acceptedEpoch,
      bool acceptedPreview,
      ) => _StateTelemetryParts(this)._featureReceiveMobile(r, capture, uncertainty, acceptedTrip, acceptedUser, phoneReading, acceptedEpoch, acceptedPreview);

  Future<void> flushQueue() => _StateSyncParts(this)._featureFlushQueue();

  Future<List<Map<String, dynamic>>> scanBluetooth() => _StateDeviceParts(this)._featureScanBluetooth();
  Future<void> connectBluetooth(String id) => _StateDeviceParts(this)._featureConnectBluetooth(id);

  Future<void> enablePhoneGps() => _StateDeviceParts(this)._featureEnablePhoneGps();

  void disconnectDevice() => _StateDeviceParts(this)._featureDisconnectDevice();

  // True only while fresh status packets are arriving from the real ESP32.
  // Unlike a BLE connection flag, this also checks the age of the last packet.
  bool get liveBleReading {
    if (!gateway.bleConnected ||
        transport != 'ble' ||
        _lastMobileReceipt == null) {
      return false;
    }
    final ageMs = DateTime.now()
        .toUtc()
        .difference(_lastMobileReceipt!)
        .inMilliseconds;
    return ageMs >= 0 && ageMs <= 3500;
  }

  Map<String, dynamic>? get deviceStatus => telemetry?['status'] is Map
      ? Map<String, dynamic>.from(telemetry!['status'] as Map)
      : null;
  bool get gpsFixed {
    final stamp = DateTime.tryParse(position?['captured_at']?.toString() ?? '');
    if (stamp == null) return false;
    final age = DateTime.now().toUtc().difference(stamp).inMilliseconds;
    return age >= -1000 && age <= 3000;
  }

  String get gpsSourceLabel => !gpsFixed
      ? 'No fresh valid location'
      : position?['position_source'] == 'phone_gps'
      ? 'Phone GPS'
      : position?['position_source'] == 'external_gps'
      ? 'External GPS'
      : 'No valid location';
  double? get speedKph => gpsFixed && position?['speed_mps'] is num
      ? (position!['speed_mps'] as num).toDouble() * 3.6
      : null;
  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    unawaited(gateway.dispose());
    _client.close();
    super.dispose();
  }
}


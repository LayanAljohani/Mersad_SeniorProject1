// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../state/app_state.dart';

extension _StateStorageParts on AppState {
  Future<void> _featureLoad() async {
    if (!persist) return;
    final epoch = _sessionEpoch;
    try {
      final raw = await SharedPreferencesAsync().getString('mersad.local.v2');
      if (!_currentSession(epoch) || raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      token = j['token'] ?? '';
      rememberSession = j['rememberSession'] ?? true;
      _biometricDeviceId = j['biometricDeviceId'] ?? _biometricDeviceId;
      userId = j['userId'] ?? '';
      avatarBase64 = userId.isNotEmpty && j['avatarOwnerId'] == userId
          ? j['avatarBase64']
          : null;
      pairedDeviceId = j['pairedDeviceId'];
      demoDevice = (j['demoDevice'] as Map?)?.cast<String, String>();
      // Deployment configuration belongs to this release. A cached LAN IP
      // must not override an updated endpoint after the Mac's DHCP lease changes.
      companyRecords = (j['companyRecords'] as List? ?? [])
          .map((v) => Map<String, dynamic>.from(v))
          .toList();
      _serverTrips = (j['trips'] as List? ?? [])
          .map((v) => DeliveryTrip.fromJson(Map<String, dynamic>.from(v)))
          .toList();
      for (final t in _serverTrips) {
        if (t.status == 'active') activeTrip = t;
      }
      tripStarted = DateTime.tryParse(j['tripStarted'] ?? '');
      role = j['role'] ?? 'rider';
      riderName = j['name'] ?? riderName;
      phone = j['phone'] ?? phone;
      email = j['email'] ?? email;
      publicRiderId = j['publicRiderId'];
      companyStatus = j['companyStatus'] ?? 'approved';
      notifications = j['notifications'] ?? true;
      if (token.isNotEmpty) {
        try {
          _user(await api('/me'));
          await refreshWorkspace();
        } catch (e) {
          if (_currentSession(epoch) && e is ApiException && e.status == 401) {
            token = '';
          }
        }
      }
    } catch (_) {
      if (_currentSession(epoch)) token = '';
    }
  }

  Future<void> _featureSave() async {
    if (persist) {
      await SharedPreferencesAsync().setString(
        'mersad.local.v2',
        jsonEncode({
          'token': rememberSession ? token : '',
          'rememberSession': rememberSession,
          'biometricDeviceId': _biometricDeviceId,
          'userId': userId,
          'avatarOwnerId': userId,
          'avatarBase64': avatarBase64,
          'pairedDeviceId': pairedDeviceId,
          'demoDevice': demoDevice,
          'companyRecords': companyRecords,
          'trips': _serverTrips.map((t) => t.toJson()).toList(),
          'tripStarted': tripStarted?.toIso8601String(),
          'role': role,
          'name': riderName,
          'phone': phone,
          'email': email,
          'publicRiderId': publicRiderId,
          'companyStatus': companyStatus,
          'notifications': notifications,
        }),
      );
    }
    if (!_disposed) _publishStateUpdate();
  }
}

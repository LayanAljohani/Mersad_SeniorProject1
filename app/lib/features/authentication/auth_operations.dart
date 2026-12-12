// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../state/app_state.dart';

extension _StateAuthParts on AppState {
  void _featureUser(dynamic data) {
    final u = Map<String, dynamic>.from(data as Map);
    userId = u['id'];
    role = u['role'];
    riderName = u['name'];
    phone = u['phone'];
    email = u['email'];
    nationalId = u['national_id'];
    drivingLicense = u['driving_license'];
    commercialRegistration = u['commercial_registration'];
    publicRiderId = u['public_rider_id'];
    companyStatus = u['company_status'] ?? 'approved';
    accountCreatedAt = u['account_created_at'];
    avatarBase64 = u['avatar_base64'];
  }

  Future<void> _featureAuthenticate({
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
  }) async {
    final epoch = ++_sessionEpoch;
    _acceptRecording = false;
    final data = await api(
      '/auth/${name == null ? 'login' : 'register'}',
      method: 'POST',
      body: {
        'role': role,
        'email': email,
        'password': password,
        if (name != null) ...{
          'name': name,
          'phone': phone,
          if (nationalId != null && nationalId.trim().isNotEmpty)
            'national_id': nationalId.trim(),
          if (drivingLicense != null && drivingLicense.trim().isNotEmpty)
            'driving_license': drivingLicense.trim(),
          if (commercialRegistration != null &&
              commercialRegistration.trim().isNotEmpty)
            'commercial_registration': commercialRegistration.trim(),
          if (companyName != null && companyName.trim().isNotEmpty)
            'company_name': companyName.trim(),
          if (companyCode != null && companyCode.trim().isNotEmpty)
            'company_code': companyCode.trim(),
        },
      },
    );
    rememberSession = remember;
    token = data['token'];
    _user(data['user']);
    previewMode = false;
    await refreshWorkspace();
    if (!_currentSession(epoch)) throw StateError('Account changed');
    _acceptRecording = true;
    await save();
    if (!_currentSession(epoch)) throw StateError('Account changed');
    if (!companyPending) await connectTelemetry();
    if (name == null &&
        role == 'rider' &&
        _enrollBiometricAfterPassword &&
        _currentSession(epoch)) {
      await _enrollBiometric(password, epoch);
    }
  }

  Future<void> _featureSignInBiometric({String? identifier}) async {
    final originalEpoch = _sessionEpoch;
    if (!await BiometricStore.supported()) {
      throw StateError(
        'Biometric sign in requires Face ID or Touch ID configured on this iPhone.',
      );
    }
    if (!_currentSession(originalEpoch)) throw StateError('Account changed');
    final protected = await BiometricStore.readCredential();
    if (!_currentSession(originalEpoch)) throw StateError('Account changed');
    Map<String, dynamic>? stored;
    try {
      if (protected != null) {
        stored = Map<String, dynamic>.from(jsonDecode(protected));
      }
    } catch (_) {}
    if (stored == null ||
        stored['server_url'] != _biometricIssuer ||
        stored['credential'] is! String ||
        stored['user_id'] is! String) {
      _enrollBiometricAfterPassword = true;
      throw StateError(
        'Sign in once with your password to enable biometric login on this device.',
      );
    }
    final epoch = ++_sessionEpoch;
    _acceptRecording = false;
    dynamic data;
    try {
      data = await api(
        '/auth/biometric/login',
        method: 'POST',
        body: {
          'credential': stored['credential'],
          'role': 'rider',
          if (identifier != null && identifier.trim().isNotEmpty)
            'identifier': identifier.trim(),
        },
      );
    } catch (e) {
      if (_currentSession(epoch) && e is ApiException && e.status == 401) {
        _enrollBiometricAfterPassword = true;
      }
      rethrow;
    }
    if (!_currentSession(epoch)) throw StateError('Account changed');
    final user = Map<String, dynamic>.from(data['user']);
    if (user['role'] != 'rider' || user['id'] != stored['user_id']) {
      throw StateError(
        'Biometric credential does not belong to this rider account.',
      );
    }
    rememberSession = true;
    token = data['token'];
    _user(user);
    previewMode = false;
    await refreshWorkspace();
    if (!_currentSession(epoch)) throw StateError('Account changed');
    _acceptRecording = true;
    await save();
    if (!_currentSession(epoch)) throw StateError('Account changed');
    await connectTelemetry();
  }

  Future<void> _featureEnrollBiometric(String password, int epoch) async {
    _enrollBiometricAfterPassword = false;
    try {
      final enrollment = await api(
        '/auth/biometric/enroll',
        method: 'POST',
        body: {'current_password': password, 'device_id': _biometricDeviceId},
      );
      if (!_currentSession(epoch)) return;
      final protected = jsonEncode({
        'version': 1,
        'server_url': _biometricIssuer,
        'user_id': userId,
        'credential_id': enrollment['credential_id'],
        'credential': enrollment['credential'],
        'expires_at': enrollment['expires_at'],
      });
      final saved = await BiometricStore.saveCredential(protected);
      if (!_currentSession(epoch)) return;
      if (!saved) {
        await api(
          '/auth/biometric/revoke',
          method: 'POST',
          body: {'credential_id': enrollment['credential_id']},
        );
        lastError =
        'Biometric login could not be enabled. Sign in with your password.';
      }
    } catch (_) {
      if (_currentSession(epoch)) {
        lastError =
        'Biometric login could not be enabled. Sign in with your password.';
      }
    }
    if (!_disposed && _currentSession(epoch)) _publishStateUpdate();
  }

  Future<void> _featureLogout() async {
    riderRegistrationDraft.clear();
    final epoch = ++_sessionEpoch;
    _acceptRecording = false;
    _poll?.cancel();
    // Start revocation using the old headers, then clear private UI state before
    // any await. Existing accepted records retain their captured queue owner.
    final revocation = token.isEmpty
        ? Future<dynamic>.value()
        : api('/auth/logout', method: 'POST').catchError((Object _) => null);
    final closing = gateway.disconnect();
    final stopping = gateway.stopLocation();
    token = '';
    userId = '';
    _enrollBiometricAfterPassword = false;
    nationalId = drivingLicense = commercialRegistration = publicRiderId = null;
    companyStatus = 'approved';
    accountCreatedAt = null;
    avatarBase64 = null;
    position = null;
    telemetry = null;
    _lastMobileReceipt = null;
    _latestCapture = null;
    _positionSource = null;
    deviceLinked = telemetryAvailable = false;
    demoDevice = null;
    telemetryMessage = 'Not connected';
    previewMode = false;
    _serverTrips = [];
    companyRecords = [];
    companies.clear();
    events = [];
    riders = [];
    analytics = {};
    tripDetail = {};
    selectedTrip = null;
    selectedEntity = null;
    activeTrip = null;
    tripStarted = null;
    queuedSamples = 0;
    if (!_disposed) _publishStateUpdate();
    await Future.wait([_recording, closing, stopping, revocation]);
    if (_currentSession(epoch)) await save();
  }

  Future<void> _featureChangePassword(String current, String next) async {
    if (previewMode) return;
    await api(
      '/me/password',
      method: 'POST',
      body: {'current_password': current, 'new_password': next},
    );
  }
}

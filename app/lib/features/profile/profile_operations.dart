// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../state/app_state.dart';

extension _StateProfileParts on AppState {
  Future<void> _featureUpdateProfile({
    String? name,
    String? phone,
    String? email,
    String? commercialRegistration,
    String? photoBase64,
  }) async {
    final epoch = _sessionEpoch, owner = userId, bearer = token;
    final body = {
      'name': name ?? riderName,
      'phone': phone ?? this.phone,
      'email': email ?? this.email,
      if (role == 'manager')
        'commercial_registration':
        commercialRegistration ?? this.commercialRegistration,
    };
    if (photoBase64 != null) body['avatar_base64'] = photoBase64;
    if (!previewMode && token.isNotEmpty) {
      final updated = await api('/me', method: 'PATCH', body: body);
      if (!_currentSession(epoch) || userId != owner || token != bearer) {
        throw StateError('Account changed');
      }
      _user(updated);
    } else if (previewMode) {
      if (photoBase64 != null) avatarBase64 = photoBase64;
      riderName = body['name'] as String;
      this.phone = body['phone'] as String;
      this.email = body['email'] as String;
      if (role == 'manager') {
        this.commercialRegistration = body['commercial_registration'];
      }
    }
    if (_currentSession(epoch)) await save();
  }
}

// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../state/app_state.dart';

extension _StateCompanyParts on AppState {
  Future<String?> _featureLinkCompany(String code) async {
    if (previewMode) {
      final name = {
        'HS001': 'HungerStation',
        'JZ001': 'Jahez',
        'KT001': 'Keeta',
        'MRS-JED-4821': 'Delivery Company',
      }[code.trim().toUpperCase()];
      if (name == null) return 'Use preview code HS001, JZ001 or KT001';
      if (!companies.contains(name)) companies.add(name);
      _publishStateUpdate();
      return null;
    }
    try {
      await api('/companies/link', method: 'POST', body: {'code': code});
      await refreshWorkspace();
      return null;
    } catch (e) {
      return readableError(e);
    }
  }

  Future<void> _featureRefreshCompanyStatus() async {
    if (previewMode || role != 'manager' || token.isEmpty) return;
    final epoch = _sessionEpoch;
    final data = await api('/me');
    if (!_currentSession(epoch)) throw StateError('Account changed');
    _user(data);
    if (!companyPending) await refreshWorkspace();
    if (_currentSession(epoch)) await save();
  }
}

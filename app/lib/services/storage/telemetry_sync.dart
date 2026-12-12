// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../state/app_state.dart';

extension _StateSyncParts on AppState {
  Future<void> _featureFlushQueue() async {
    if (_flushing || token.isEmpty || previewMode || !gateway.supported) return;
    _flushing = true;
    final epoch = _sessionEpoch, owner = userId;
    try {
      while (_currentSession(epoch)) {
        final rows = await gateway.pending(owner);
        if (!_currentSession(epoch)) return;
        if (rows.isEmpty) break;
        final first = rows.first, trip = first['trip_id'];
        if (first['kind'] == 'sample') {
          final batch = rows
              .takeWhile((r) => r['trip_id'] == trip && r['kind'] == 'sample')
              .toList();
          await api(
            '/trips/$trip/samples',
            method: 'POST',
            body: batch.map((r) => r['body']).toList(),
          );
          await gateway.acknowledge(batch.map((r) => r['id'] as int).toList());
        } else {
          await api(
            '/trips/$trip/${first['kind']}',
            method: 'POST',
            body: first['body'],
          );
          await gateway.acknowledge([first['id'] as int]);
        }
      }
      if (!_currentSession(epoch)) return;
      lastError = '';
      serverAvailable = true;
    } catch (e) {
      if (!_currentSession(epoch)) return;
      if (e is ApiException) lastError = 'Sync needs attention: ${e.message}';
      serverAvailable = false;
    } finally {
      final pending = await gateway.pendingCount(owner);
      _flushing = false;
      if (_currentSession(epoch)) {
        queuedSamples = pending;
        _publishStateUpdate();
      }
    }
  }
}

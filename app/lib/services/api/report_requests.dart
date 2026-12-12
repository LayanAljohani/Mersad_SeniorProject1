// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../state/app_state.dart';

extension _StateReportParts on AppState {
  Future<List<int>> _featureExportReport({
    required String reportType,
    required String format,
    String period = 'last7',
    String? companyId,
    String? riderId,
    String? eventType,
  }) async {
    final epoch = _sessionEpoch, owner = userId, bearer = token;
    if (token.isEmpty || userId.isEmpty) {
      throw StateError('Sign in to export reports');
    }
    if (!{
      'trips',
      'riders',
      'events',
      'route_compliance',
      'patterns',
      'hotspots',
    }.contains(reportType) ||
        !{'csv', 'pdf', 'xlsx'}.contains(format)) {
      throw StateError('Unsupported report format');
    }
    if (companyId != null &&
        !companyRecords.any((company) => company['id'] == companyId)) {
      throw StateError('Report is outside your company workspace');
    }
    final uri =
    Uri.parse(
      '${serverUrl.replaceFirst(RegExp(r'/+$'), '')}/api/reports/export',
    ).replace(
      queryParameters: {
        'type': reportType,
        'format': format,
        'period': period,
        'company_id': ?companyId,
        'rider_id': ?riderId,
        'event_type': ?eventType,
      },
    );
    final capturedHeaders = Map<String, String>.from(headers);
    final response = await _client
        .get(uri, headers: capturedHeaders)
        .timeout(const Duration(seconds: 30));
    if (!_currentSession(epoch) || owner != userId || bearer != token) {
      throw StateError('Account changed');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      String message = 'Report export failed (${response.statusCode})';
      try {
        final data = jsonDecode(response.body);
        if (data is Map && data['detail'] is String) message = data['detail'];
      } catch (_) {}
      throw ApiException(response.statusCode, message);
    }
    return response.bodyBytes;
  }
}

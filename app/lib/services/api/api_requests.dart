// Moved implementations; the owning state and lifecycle remain unchanged.
part of '../../state/app_state.dart';

extension _StateApiParts on AppState {
  Future<dynamic> _featureApi(
      String path, {
        String method = 'GET',
        Object? body,
        Duration timeout = const Duration(seconds: 30),
      }) async {
    final epoch = _sessionEpoch;
    final uri = Uri.parse(
      '${serverUrl.replaceFirst(RegExp(r'/+$'), '')}/api$path',
    );
    Future<http.Response> send() => (method == 'POST'
        ? _client.post(
      uri,
      headers: headers,
      body: jsonEncode(body ?? {}),
    )
        : method == 'PATCH'
        ? _client.patch(uri, headers: headers, body: jsonEncode(body))
        : _client.get(uri, headers: headers))
        .timeout(timeout);
    // Reading data and signing in are safe to send twice, so they are retried
    // once when the server is slow or the connection drops. Creating things
    // (register, start trip…) is not retried, so nothing is made twice.
    final retry = method == 'GET' || path == '/auth/login';
    http.Response response;
    try {
      try {
        response = await send();
      } on TimeoutException {
        if (!retry) rethrow;
        response = await send();
      } on http.ClientException {
        if (!retry) rethrow;
        await Future<void>.delayed(const Duration(seconds: 1));
        response = await send();
      }
    } on TimeoutException {
      throw StateError(
        'The server is taking too long to respond. Check your internet connection and try again.',
      );
    } on http.ClientException {
      throw StateError(
        'Could not reach the server. Check your internet connection and try again.',
      );
    }
    if (!_currentSession(epoch)) throw StateError('Account changed');
    dynamic data;
    try {
      data = jsonDecode(response.body);
    } catch (_) {
      data = response.body;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = data is Map ? data['detail'] : null;
      throw ApiException(
        response.statusCode,
        detail is String ? detail : detail is List ? detail.whereType<Map>().map((e) => (e['msg'] ?? 'Invalid input').toString().replaceFirst('Value error, ', '')).join('\n') : 'Request failed (${response.statusCode})',
      );
    }
    return data;
  }
}

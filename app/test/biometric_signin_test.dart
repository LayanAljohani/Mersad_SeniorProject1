import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mersad_app/state/app_state.dart';

const channel = MethodChannel('com.mersad/biometric');
const fakeCredential =
    'xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx';
Map<String, dynamic> get user => {
  'id': 'rider-owner',
  'role': 'rider',
  'name': 'Rider Owner',
  'email': 'owner@example.com',
  'phone': '+966501234567',
  'public_rider_id': 'MRABC123',
};
String envelope({String? server}) => jsonEncode({
  'version': 1,
  'server_url': server ?? AppState.apiBase,
  'user_id': 'rider-owner',
  'credential_id': 'a' * 32,
  'credential': fakeCredential,
  'expires_at': '2099-01-01T00:00:00Z',
});
http.Client mockApi(List<http.Request> requests, {bool wrongRole = false}) =>
    MockClient((request) async {
      requests.add(request);
      dynamic result;
      switch (request.url.path) {
        case '/api/auth/login':
        case '/api/auth/biometric/login':
          result = {
            'token': 'normal-session',
            'user': {...user, if (wrongRole) 'role': 'manager'},
          };
          break;
        case '/api/auth/biometric/enroll':
          result = {
            'credential_id': 'a' * 32,
            'credential': fakeCredential,
            'expires_at': '2099-01-01T00:00:00Z',
          };
          break;
        case '/api/companies':
        case '/api/trips':
        case '/api/events':
          result = [];
          break;
        case '/api/telemetry':
          result = {'fresh': false, 'status': null};
          break;
        default:
          result = {};
      }
      return http.Response(
        jsonEncode(result),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  test('password login alone never enrolls a biometric credential', () async {
    var saves = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'supported') return true;
          if (call.method == 'save') {
            saves++;
            return true;
          }
          return null;
        });
    final requests = <http.Request>[];
    final state = AppState(persist: false, client: mockApi(requests));
    await state.authenticate(
      role: 'rider',
      email: 'owner@example.com',
      password: 'Password123',
    );
    expect(requests.where((r) => r.url.path.endsWith('/enroll')), isEmpty);
    expect(saves, 0);
    state.dispose();
  });
  test('explicit biometric tap then password login enrolls only into protected store', () async {
    String? protected;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'supported') return true;
          if (call.method == 'read') return null;
          if (call.method == 'save') {
            protected = (call.arguments as Map)['credential'];
            return true;
          }
          return null;
        });
    final requests = <http.Request>[];
    final state = AppState(persist: false, client: mockApi(requests));
    await expectLater(state.signInBiometric(), throwsA(isA<StateError>()));
    await state.authenticate(
      role: 'rider',
      email: 'owner@example.com',
      password: 'Password123',
    );
    final enrollment = requests.singleWhere(
      (r) => r.url.path.endsWith('/enroll'),
    );
    expect(jsonDecode(enrollment.body)['current_password'], 'Password123');
    expect(jsonDecode(protected!)['credential'], fakeCredential);
    expect(jsonDecode(protected!)['user_id'], 'rider-owner');
    await state.authenticate(
      role: 'rider',
      email: 'owner@example.com',
      password: 'Password123',
    );
    expect(requests.where((r) => r.url.path.endsWith('/enroll')).length, 1);
    state.dispose();
  });
  test(
    'protected credential signs in only for its bound rider and issuer',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async => call.method == 'supported'
                ? true
                : call.method == 'read'
                ? envelope()
                : null,
          );
      final requests = <http.Request>[];
      final state = AppState(persist: false, client: mockApi(requests));
      await state.signInBiometric(identifier: 'MRABC123');
      expect(state.userId, 'rider-owner');
      expect(state.token, 'normal-session');
      expect(
        jsonDecode(
          requests
              .firstWhere((r) => r.url.path.endsWith('/biometric/login'))
              .body,
        )['role'],
        'rider',
      );
      state.dispose();
      final mismatched = AppState(
        persist: false,
        client: mockApi(<http.Request>[]),
      )..serverUrl = 'http://different-server.test';
      await expectLater(
        mismatched.signInBiometric(),
        throwsA(isA<StateError>()),
      );
      expect(mismatched.token, isEmpty);
      mismatched.dispose();
    },
  );
  test(
    'manager response cannot be adopted through rider biometric sign in',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async => call.method == 'supported'
                ? true
                : call.method == 'read'
                ? envelope()
                : null,
          );
      final state = AppState(
        persist: false,
        client: mockApi(<http.Request>[], wrongRole: true),
      );
      await expectLater(state.signInBiometric(), throwsA(isA<StateError>()));
      expect(state.token, isEmpty);
      state.dispose();
    },
  );
  test('late protected read after logout cannot send the credential', () async {
    final read = Completer<String?>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'supported') return true;
          if (call.method == 'read') return read.future;
          return null;
        });
    final requests = <http.Request>[];
    final state = AppState(persist: false, client: mockApi(requests));
    final attempt = state.signInBiometric();
    await Future<void>.delayed(Duration.zero);
    await state.logout();
    read.complete(envelope());
    await expectLater(attempt, throwsA(isA<StateError>()));
    expect(
      requests.where((r) => r.url.path.endsWith('/biometric/login')),
      isEmpty,
    );
    state.dispose();
  });
}

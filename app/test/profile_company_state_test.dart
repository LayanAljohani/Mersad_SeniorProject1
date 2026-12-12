import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mersad_app/state/app_state.dart';

import 'app_state_test.dart' show MemoryGateway;

Map<String, dynamic> profile({
  String email = 'saved@mersad.test',
  String role = 'rider',
  String status = 'approved',
}) => {
  'id': 'owner',
  'name': 'Saved Owner',
  'phone': '+966501234567',
  'email': email,
  'role': role,
  'company_status': status,
};
void main() {
  test('rejected profile override never replaces persisted fields', () async {
    final s =
        AppState(
            persist: false,
            gateway: MemoryGateway(),
            client: MockClient((r) async {
              expect(jsonDecode(r.body)['email'], 'duplicate@mersad.test');
              return http.Response(
                jsonEncode({
                  'detail': 'An account with this email already exists',
                }),
                409,
              );
            }),
          )
          ..token = 'session'
          ..userId = 'owner'
          ..riderName = 'Saved Owner'
          ..email = 'saved@mersad.test';
    await expectLater(
      s.updateProfile(name: 'Unsaved name', email: 'duplicate@mersad.test'),
      throwsA(isA<ApiException>()),
    );
    expect(s.riderName, 'Saved Owner');
    expect(s.email, 'saved@mersad.test');
    s.dispose();
  });
  test(
    'successful profile overrides commit returned canonical fields',
    () async {
      final s =
          AppState(
              persist: false,
              gateway: MemoryGateway(),
              client: MockClient(
                (r) async => http.Response(
                  jsonEncode(profile(email: 'updated@mersad.test')),
                  200,
                ),
              ),
            )
            ..token = 'session'
            ..userId = 'owner'
            ..email = 'saved@mersad.test';
      await s.updateProfile(email: 'updated@mersad.test');
      expect(s.email, 'updated@mersad.test');
      expect(s.riderName, 'Saved Owner');
      s.dispose();
    },
  );
  test('late profile response after logout never restores owner', () async {
    final delayed = Completer<http.Response>();
    final s =
        AppState(
            persist: false,
            gateway: MemoryGateway(),
            client: MockClient(
              (r) async => r.method == 'PATCH'
                  ? delayed.future
                  : http.Response('{}', 200),
            ),
          )
          ..token = 'session'
          ..userId = 'owner'
          ..email = 'saved@mersad.test';
    final result = s.updateProfile(email: 'updated@mersad.test');
    await s.logout();
    delayed.complete(
      http.Response(jsonEncode(profile(email: 'updated@mersad.test')), 200),
    );
    await expectLater(result, throwsA(isA<StateError>()));
    expect(s.userId, isEmpty);
    expect(s.token, isEmpty);
    s.dispose();
  });
  test(
    'pending manager authenticates without requesting protected workspace',
    () async {
      final paths = <String>[];
      final s = AppState(
        persist: false,
        gateway: MemoryGateway(),
        client: MockClient((r) async {
          paths.add(r.url.path);
          return http.Response(
            jsonEncode({
              'token': 'pending-token',
              'user': profile(role: 'manager', status: 'pending'),
            }),
            200,
          );
        }),
      );
      await s.authenticate(
        role: 'manager',
        email: 'saved@mersad.test',
        password: 'Password123',
      );
      expect(s.companyPending, isTrue);
      expect(s.companyRecords, isEmpty);
      expect(paths, ['/api/auth/login']);
      s.dispose();
    },
  );
}

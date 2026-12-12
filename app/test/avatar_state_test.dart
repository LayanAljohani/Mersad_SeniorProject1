import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mersad_app/state/app_state.dart';

import 'app_state_test.dart' show MemoryGateway;

void main() {
  test(
    'rejected photo upload preserves current owner photo and profile',
    () async {
      final s =
          AppState(
              persist: false,
              gateway: MemoryGateway(),
              client: MockClient((r) async {
                expect(jsonDecode(r.body)['avatar_base64'], 'selected-photo');
                return http.Response('{"detail":"Invalid image"}', 422);
              }),
            )
            ..token = 'session'
            ..userId = 'owner'
            ..riderName = 'Saved Owner'
            ..avatarBase64 = 'saved-photo';
      await expectLater(
        s.updateProfile(name: 'Unsaved Name', photoBase64: 'selected-photo'),
        throwsA(isA<ApiException>()),
      );
      expect(s.avatarBase64, 'saved-photo');
      expect(s.riderName, 'Saved Owner');
      s.dispose();
    },
  );
  test(
    'late photo upload after logout cannot attach image to another account',
    () async {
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
            ..avatarBase64 = 'saved-photo';
      final result = s.updateProfile(photoBase64: 'selected-photo');
      await s.logout();
      expect(s.avatarBase64, isNull);
      s.token = 'another-session';
      s.userId = 'another-owner';
      delayed.complete(
        http.Response(
          jsonEncode({
            'id': 'owner',
            'name': 'Old Owner',
            'role': 'rider',
            'phone': '',
            'email': 'old@mersad.test',
            'avatar_base64': 'selected-photo',
          }),
          200,
        ),
      );
      await expectLater(result, throwsA(isA<StateError>()));
      expect(s.avatarBase64, isNull);
      expect(s.userId, 'another-owner');
      s.dispose();
    },
  );
}

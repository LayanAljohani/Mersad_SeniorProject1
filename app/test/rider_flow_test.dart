import 'package:material_ui/material_ui.dart';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:go_router/go_router.dart';
import 'package:mersad_app/features/authentication/auth_page.dart';
import 'package:mersad_app/main.dart';
import 'package:mersad_app/features/rider/rider_page.dart';
import 'package:mersad_app/state/app_state.dart';

// Checks the rider screen order agreed with the team:
// Login → Connect Device (Connect / Skip for now), Trip screen with Start Trip
// (no Generate Route) where the map opens the full map.
void main() {
  GoRouter routerOf(WidgetTester tester) =>
      GoRouter.of(tester.element(
        find.byWidgetPredicate((w) => w is RiderPage || w is AuthPage).first,
      ));

  Future<void> show(WidgetTester tester, AppState state, String path) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(MersadApp(state: state, initialLocation: path));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  // Lets the artwork JSON finish loading. Scenes are cached across tests, so a
  // load left unfinished in one test would never complete in the next.
  Future<void> loadArtwork(WidgetTester tester, String label) async {
    for (var i = 0; i < 50 && find.bySemanticsLabel(label).evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
  }

  testWidgets('trip screen has Start Trip, no Generate Route, map opens full map',
      (tester) async {
    final handle = tester.ensureSemantics();
    final state = AppState(persist: false)..previewMode = true;
    await show(tester, state, '/rider/trip-details');
    expect(find.text('Generate Route'), findsNothing);
    expect(find.bySemanticsLabel('Generate Route'), findsNothing);
    expect(find.bySemanticsLabel('Start Trip'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Open full map'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(routerOf(tester).routeInformationProvider.value.uri.path,
        '/rider/route');
    expect(find.bySemanticsLabel('Start Trip'), findsOneWidget);
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('connect device after login has Connect and Skip for now',
      (tester) async {
    final state = AppState(persist: false)
      ..role = 'rider'
      ..token = 'signed-in-rider';
    await show(tester, state, '/rider/connect-device?from=login');
    expect(find.text('Connect'), findsOneWidget);
    expect(find.text('Skip for now'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    await tester.tap(find.text('Skip for now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(routerOf(tester).routeInformationProvider.value.uri.path,
        '/rider/home');
    final handle = tester.ensureSemantics();
    await loadArtwork(tester, 'Trips');
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('login shows errors under fields and wrong password on the form',
      (tester) async {
    final sent = <Map<String, dynamic>>[];
    final state = AppState(
      persist: false,
      client: MockClient((r) async {
        sent.add(jsonDecode(r.body) as Map<String, dynamic>);
        return http.Response(
            jsonEncode({'detail': 'Email or password is incorrect'}), 401);
      }),
    );
    await show(tester, state, '/rider/login');
    await tester.tap(find.text('Sign in').first);
    await tester.pump();
    expect(find.text('Please enter your email, Rider ID or phone number'),
        findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);
    expect(sent, isEmpty);

    await tester.enterText(find.byType(EditableText).at(0), '0500000012');
    await tester.enterText(find.byType(EditableText).at(1), 'Wrong1234');
    await tester.pump();
    expect(find.text('Please enter your password'), findsNothing);
    await tester.tap(find.text('Sign in').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(sent.single['email'], '+966500000012');
    expect(find.text('Email or password is incorrect'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('the Dashboard button on Home opens Dashboard',
      (tester) async {
    final handle = tester.ensureSemantics();
    final state = AppState(persist: false)..previewMode = true;
    await show(tester, state, '/rider/home');
    await loadArtwork(tester, 'Trips');
    await tester.tap(find.bySemanticsLabel('Dashboard'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(routerOf(tester).routeInformationProvider.value.uri.path,
        '/rider/dashboard');
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('Home says Trips and See All opens every trip unfiltered',
      (tester) async {
    final handle = tester.ensureSemantics();
    final state = AppState(persist: false)
      ..previewMode = true
      ..companyFilter = 'Jahez';
    await show(tester, state, '/rider/home');
    await loadArtwork(tester, 'Trips');
    expect(find.textContaining('Incoming'), findsNothing);
    await tester.tap(find.bySemanticsLabel('See All'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(routerOf(tester).routeInformationProvider.value.uri.path,
        '/rider/my-trips');
    expect(state.companyFilter, 'All');
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('Trips and Device tabs next to the Dashboard button still work',
      (tester) async {
    final handle = tester.ensureSemantics();
    final state = AppState(persist: false)..previewMode = true;
    for (final (x, path) in [(165.0, '/rider/my-trips'), (275.0, '/rider/my-device')]) {
      await show(tester, state, '/rider/home');
      await loadArtwork(tester, 'Trips');
      await tester.tapAt(Offset(x, 900));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(routerOf(tester).routeInformationProvider.value.uri.path, path);
      if (path == '/rider/my-device') await loadArtwork(tester, 'Unlink Device');
    }
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('Back on Change Password returns to the settings, not login',
      (tester) async {
    final handle = tester.ensureSemantics();
    final state = AppState(persist: false)..previewMode = true;
    for (final from in ['profile', 'edit-profile']) {
      await tester.pumpWidget(const SizedBox());
      await show(tester, state, '/rider/change-password?from=$from');
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(routerOf(tester).routeInformationProvider.value.uri.path,
          '/rider/$from');
    }
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('Change Password checks the fields, then updates and goes back',
      (tester) async {
    final sent = <Map<String, dynamic>>[];
    var wrongCurrent = true;
    final state = AppState(
      persist: false,
      client: MockClient((r) async {
        if (r.url.path.endsWith('/me/password')) {
          sent.add(jsonDecode(r.body) as Map<String, dynamic>);
          return wrongCurrent
              ? http.Response(
                  jsonEncode({'detail': 'Current password is incorrect'}), 403)
              : http.Response(jsonEncode({'ok': true}), 200);
        }
        return http.Response('[]', 200);
      }),
    )
      ..role = 'rider'
      ..token = 'signed-in-rider';
    await show(tester, state, '/rider/change-password?from=profile');
    expect(find.text('Change password'), findsOneWidget);
    await tester.tap(find.text('Update Password'));
    await tester.pump();
    expect(find.text('Please enter your current password'), findsOneWidget);
    expect(sent, isEmpty);

    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), 'Walaa1234');
    await tester.enterText(fields.at(1), 'newpass12');
    await tester.enterText(fields.at(2), 'Other1234');
    await tester.tap(find.text('Update Password'));
    await tester.pump();
    expect(find.text('Include an uppercase letter and a number.'),
        findsOneWidget);
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(sent, isEmpty);

    await tester.enterText(fields.at(1), 'NewPass2026');
    await tester.enterText(fields.at(2), 'NewPass2026');
    await tester.tap(find.text('Update Password'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(sent.single,
        {'current_password': 'Walaa1234', 'new_password': 'NewPass2026'});
    expect(find.text('Current password is incorrect'), findsOneWidget);
    expect(routerOf(tester).routeInformationProvider.value.uri.path,
        '/rider/change-password');

    wrongCurrent = false;
    await tester.tap(find.text('Update Password'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(routerOf(tester).routeInformationProvider.value.uri.path,
        '/rider/profile');
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('My Device has no Battery row and Unlink warns when no device',
      (tester) async {
    final handle = tester.ensureSemantics();
    final state = AppState(persist: false)
      ..role = 'rider'
      ..token = 'signed-in-rider';
    await show(tester, state, '/rider/my-device');
    await loadArtwork(tester, 'Unlink Device');
    expect(find.text('Battery'), findsNothing);
    expect(find.text('84%'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Unlink Device'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
        find.text(
            "You haven't connected a device yet, so there is nothing to unlink."),
        findsOneWidget);
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('Connect Device lights the steps, lists motorcycles, Device Connected, then Home',
      (tester) async {
    final handle = tester.ensureSemantics();
    final state = AppState(persist: false)
      ..role = 'rider'
      ..token = 'signed-in-rider';
    await show(tester, state, '/rider/connect-device?from=login');
    expect(find.text('Searching…'), findsOneWidget);
    expect(find.text('Motorcycle MC-0412'), findsNothing);
    expect(find.text('Turn on your motorcycle'), findsOneWidget);
    // Turning on the motorcycle takes 5 seconds before Bluetooth lights.
    await tester.pump(const Duration(milliseconds: 4000));
    expect(find.text('Searching…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Searching…'), findsNothing);
    expect(find.text('Motorcycle MC-0412'), findsOneWidget);
    expect(find.text('Motorcycle MC-0587'), findsOneWidget);
    expect(find.text('Device ID: ESP32-9B27'), findsOneWidget);

    await tester.tap(find.text('Motorcycle MC-0587'));
    await tester.pump();
    await tester.tap(find.text('Connect'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(routerOf(tester).routeInformationProvider.value.uri.path,
        '/rider/device-connected');
    expect(state.demoDevice?['id'], 'MC-0587');
    await loadArtwork(tester, 'Continue');
    expect(find.text('Device Connected'), findsOneWidget);
    expect(find.text('Motorcycle MC-0587'), findsOneWidget);
    expect(find.text('ID: ESP32-9B27'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(routerOf(tester).routeInformationProvider.value.uri.path,
        '/rider/home');
    await loadArtwork(tester, 'Trips');

    await tester.pumpWidget(const SizedBox());
    await show(tester, state, '/rider/my-device');
    await loadArtwork(tester, 'Unlink Device');
    expect(find.text('Motorcycle MC-0587'), findsOneWidget);
    expect(find.text('Connected'), findsWidgets);
    await tester.tap(find.bySemanticsLabel('Unlink Device'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(state.demoDevice, isNull);
    expect(find.text('Motorcycle MC-0587'), findsNothing);
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('Change Password needs a signed-in rider', (tester) async {
    final state = AppState(persist: false);
    await show(tester, state, '/rider/change-password');
    expect(find.text('Change password'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });
}

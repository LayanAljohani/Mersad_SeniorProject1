import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mersad_app/main.dart';
import 'package:mersad_app/features/authentication/auth_page.dart';
import 'package:mersad_app/features/rider/rider_page.dart';
import 'package:mersad_app/state/app_state.dart';

void main() {
  testWidgets('standalone rider-app renders its own product page', (
    tester,
  ) async {
    final state = AppState(persist: false)..previewMode = true;
    await tester.pumpWidget(
      MersadApp(state: state, initialLocation: '/rider/home'),
    );
    await tester.pump();
    expect(entryRole, 'rider');
    expect(find.byType(RiderPage), findsOneWidget);
    expect(find.byType(AuthPage), findsNothing);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });
  testWidgets(
    'other product and developer routes are rejected even in fixtures',
    (tester) async {
      for (final route in [
        '/manager/dashboard',
        '/rider/datasets',
        '/rider/not-a-page',
      ]) {
        final state = AppState(persist: false)..previewMode = true;
        await tester.pumpWidget(
          MersadApp(key: UniqueKey(), state: state, initialLocation: route),
        );
        await tester.pump();
        expect(find.text('Page not found'), findsOneWidget, reason: route);
        expect(find.byType(RiderPage), findsNothing);
        await tester.pumpWidget(const SizedBox());
        state.dispose();
      }
    },
  );
  testWidgets('protected reload authenticates only the fixed product role', (
    tester,
  ) async {
    final state =
        AppState(
            persist: false,
            client: MockClient(
              (r) async => http.Response(
                jsonEncode(r.url.path.endsWith('/positions') ? [] : {}),
                200,
              ),
            ),
          )
          ..role = 'manager'
          ..token = 'wrong-role-session';
    await tester.pumpWidget(
      MersadApp(state: state, initialLocation: '/rider/home'),
    );
    await tester.pump();
    await tester.pump();
    final router =
        tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!
            as GoRouter;
    expect(router.routeInformationProvider.value.uri.path, '/rider/login');
    expect(find.byType(AuthPage), findsOneWidget);
    state.role = 'rider';
    state.token = 'correct-role-session';
    state.userId = 'owner';
    await state.save();
    router.go('/rider/home');
    await tester.pump();
    await tester.pump();
    expect(find.byType(RiderPage), findsOneWidget);
    var signals = 0;
    void observer() => signals++;
    router.routeInformationProvider.addListener(observer);
    state.riderName = 'Live update';
    await state.save();
    await tester.pump();
    expect(signals, 0, reason: 'Telemetry must not refresh route');
    state.token = '';
    await state.save();
    await tester.pump();
    await tester.pump();
    expect(router.routeInformationProvider.value.uri.path, '/rider/login');
    router.routeInformationProvider.removeListener(observer);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });
}

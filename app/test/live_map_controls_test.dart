import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mersad_app/core/widgets/maps/live_map.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final cache = Directory.systemTemp.createTempSync('mersad-map-controls-');
  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => cache.path,
        );
  });
  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    if (cache.existsSync()) cache.deleteSync(recursive: true);
  });
  testWidgets(
    'source map controls change the actual camera and keep marker identity',
    (tester) async {
      Map<String, dynamic>? selected;
      final row = <String, dynamic>{
        'id': 'hotspot-actual-id',
        'name': 'Hotspot one',
        'latitude': 21.54,
        'longitude': 39.20,
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveMap(
              showControls: true,
              numberedMarkers: true,
              locations: [row],
              onLocationTap: (value) => selected = value,
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
      final controller = tester
          .widget<FlutterMap>(find.byType(FlutterMap))
          .mapController!;
      expect(controller.camera.zoom, 15);
      await tester.tap(find.bySemanticsLabel('Zoom in'));
      await tester.pump();
      expect(controller.camera.zoom, 16);
      await tester.tap(find.bySemanticsLabel('Reset map'));
      await tester.pump();
      expect(controller.camera.zoom, 15);
      await tester.tap(find.bySemanticsLabel(RegExp('Hotspot one')));
      expect(identical(selected, row), isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('rider maps do not gain company-only controls', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: LiveMap())));
    await tester.pump();
    expect(find.bySemanticsLabel('Zoom in'), findsNothing);
    expect(find.bySemanticsLabel('Zoom out'), findsNothing);
    expect(find.bySemanticsLabel('Reset map'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'active rider follows subsequent GPS fixes and review maps preserve a panned camera',
    (tester) async {
      Widget page(double lat, double lon, bool follow) => MaterialApp(
        home: Scaffold(
          body: LiveMap(latitude: lat, longitude: lon, followLocation: follow),
        ),
      );
      await tester.pumpWidget(page(21.54, 39.20, true));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
      final controller = tester
          .widget<FlutterMap>(find.byType(FlutterMap))
          .mapController!;
      await tester.pumpWidget(page(21.56, 39.23, true));
      await tester.pump();
      expect(controller.camera.center.latitude, closeTo(21.56, .000001));
      expect(controller.camera.center.longitude, closeTo(39.23, .000001));
      controller.move(const LatLng(21.57, 39.24), 14);
      await tester.pumpWidget(page(21.58, 39.25, false));
      await tester.pump();
      expect(controller.camera.center.latitude, closeTo(21.57, .000001));
      expect(controller.camera.zoom, 14);
      expect(find.bySemanticsLabel('Reset map'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}

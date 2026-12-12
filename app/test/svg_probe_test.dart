import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

// A regression for the observed SVG image-pattern/opaque-white interference.
// Tests production decoration directly, independently of native text overlays.
void main() {
  testWidgets('normalized source SVG preserves white surfaces and original logo', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final d = jsonDecode(
      File('assets/artwork/rider/home.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(d['defs'], isNot(contains('<pattern')));
    final svg =
        '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="390" height="844" fill="none" viewBox="0 0 390 844">${d['defs']}${(d['layers'] as List).map((e) => e['svg'] as String).join()}</svg>';
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: key,
          child: SvgPicture.string(svg, fit: BoxFit.fill),
        ),
      ),
    );
    // SVG compilation is asynchronous and is not advanced by fake timer pumps.
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      List<int> pixel(int x, int y) {
        final offset = (y * image.width + x) * 4;
        return List.generate(4, (i) => bytes!.getUint8(offset + i));
      }

      expect(pixel(70, 204), [
        255,
        255,
        255,
        255,
      ], reason: 'opaque avatar surface');
      expect(pixel(195, 370), [
        255,
        255,
        255,
        255,
      ], reason: 'opaque sheet surface');
      final brand = pixel(55, 145);
      for (var i = 0; i < 3; i++) {
        expect(
          brand[i],
          closeTo([228, 217, 252][i], 2),
          reason: 'original logo image remains painted',
        );
      }
      image.dispose();
    });
    await tester.pumpWidget(const SizedBox());
  });
}

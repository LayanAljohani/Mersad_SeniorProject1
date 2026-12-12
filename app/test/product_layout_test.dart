import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart' show SvgPicture, vg;
import 'package:mersad_app/main.dart';
import 'package:mersad_app/state/app_state.dart';

void main() {
  for (final width in [320.0, 375.0, 414.0, 768.0, 1024.0, 1280.0, 1440.0]) {
    testWidgets('standalone source screens fit ${width.toInt()}px', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final route in ['/rider/login', '/rider/home']) {
        final state = AppState(persist: false)..previewMode = true;
        await tester.pumpWidget(
          MersadApp(key: UniqueKey(), state: state, initialLocation: route),
        );
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 25));
            for (final e in find.byType(SvgPicture).evaluate().toList()) {
              if (!e.mounted) continue;
              final picture = await vg.loadPicture(
                (e.widget as SvgPicture).bytesLoader,
                e,
              );
              picture.picture.dispose();
            }
            await vg.waitForPendingDecodes();
          });
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(
          find.byType(Text),
          findsWidgets,
          reason: 'Native source content must load',
        );
        expect(tester.takeException(), isNull, reason: '$route at $width');
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        state.dispose();
      }
    });
  }
}

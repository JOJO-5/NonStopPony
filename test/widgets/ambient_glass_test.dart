import 'dart:ui' as ui;

import 'package:alarm_clock/widgets/home_glass_background.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the software dock crop aligns with the stationary backdrop', (
    tester,
  ) async {
    const viewport = Size(390, 844);
    const pageKey = ValueKey('page');
    const cropKey = ValueKey('crop');
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(key: pageKey, child: AmbientGlassTexture()),
            Positioned(
              left: 12,
              bottom: 24,
              width: 360,
              height: 54,
              child: RepaintBoundary(
                key: cropKey,
                child: AmbientGlassTexture(
                  viewport: viewport,
                  left: 12,
                  bottom: 24,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final page = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(pageKey),
    );
    final crop = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(cropKey),
    );
    await tester.runAsync(() async {
      final pageImage = await page.toImage();
      final cropImage = await crop.toImage();
      try {
        final entire = (await pageImage.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final segment = (await cropImage.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        // Broad lighting can vary across the screen without a bright
        // ridge or a sudden color step underneath text.
        var largestStep = 0;
        for (var y = 0; y < 836; y += 4) {
          for (var x = 0; x < 382; x += 4) {
            final index = (y * 390 + x) * 4;
            for (final offset in [8 * 4, 8 * 390 * 4]) {
              for (var c = 0; c < 3; c++) {
                final step =
                    (entire.getUint8(index + c) -
                            entire.getUint8(index + offset + c))
                        .abs();
                if (step > largestStep) largestStep = step;
              }
            }
          }
        }
        expect(largestStep, lessThanOrEqualTo(5));
        const pageY = 844 - 24 - 54 + 27;
        for (final x in [10, 120, 240, 340]) {
          final pageIndex = (pageY * 390 + 12 + x) * 4;
          final cropIndex = (27 * 360 + x) * 4;
          for (var channel = 0; channel < 4; channel++) {
            expect(
              segment.getUint8(cropIndex + channel),
              closeTo(entire.getUint8(pageIndex + channel), 1),
            );
          }
        }
      } finally {
        pageImage.dispose();
        cropImage.dispose();
      }
    });
    expect(tester.hasRunningAnimations, isFalse);
  });
}

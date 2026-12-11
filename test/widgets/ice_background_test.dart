import 'dart:typed_data';

import 'package:alarm_clock/widgets/ice_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'shimmer paints a local highlight and returns to the same image',
    (tester) async {
      final pulses = ValueNotifier(0);
      addTearDown(pulses.dispose);
      const boundaryKey = ValueKey('capture');
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: boundaryKey,
              child: SizedBox(
                width: 390,
                height: 580,
                child: IceBackground(pulses: pulses),
              ),
            ),
          ),
        ),
      );
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(boundaryKey),
      );

      Future<Uint8List> capture() async => (await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          return (await image.toByteData())!.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      }))!;

      final rest = await capture();
      pulses.value++;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 330));
      final active = await capture();
      var changedPixels = 0;
      for (var i = 0; i < rest.length; i += 4) {
        if (Iterable.generate(
          3,
          (channel) => (rest[i + channel] - active[i + channel]).abs(),
        ).any((delta) => delta > 8)) {
          changedPixels++;
        }
      }
      expect(changedPixels, inInclusiveRange(100, 7000));

      await tester.pump(const Duration(milliseconds: 350));
      expect(await capture(), rest);
      expect(tester.hasRunningAnimations, isFalse);
    },
  );
}

import 'package:alarm_clock/providers/water_motion.dart';
import 'package:alarm_clock/widgets/home_glass_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('tilt is bounded, shared, and stops on pause or opt-out', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('alarm_clock/water_tilt');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<void> sample(double x, double y) async {
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeSuccessEnvelope([x, y]),
        (_) {},
      );
      await tester.pump();
    }

    late WaterMotion motion;
    Future<void> mount({bool reduced = false, bool contrast = false}) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            disableAnimations: reduced,
            highContrast: contrast,
          ),
          child: WaterMotionScope(
            child: Builder(
              builder: (context) {
                motion = context.read<WaterMotion>();
                return const Directionality(
                  textDirection: TextDirection.ltr,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AmbientGlassTexture(),
                      Positioned(
                        left: 12,
                        bottom: 24,
                        width: 300,
                        height: 48,
                        child: AmbientGlassTexture(
                          viewport: Size(800, 600),
                          left: 12,
                          bottom: 24,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();
    }

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await mount();
    expect(calls, ['listen']);
    await sample(0, 7);
    expect(motion.offset.value, Offset.zero);
    for (var i = 0; i < 24; i++) {
      await sample(25, -20);
      expect(motion.offset.value.dx.abs(), lessThanOrEqualTo(24));
      expect(motion.offset.value.dy.abs(), lessThanOrEqualTo(24));
    }
    expect(motion.offset.value.dx, closeTo(20, 1));
    expect(motion.offset.value.dy, closeTo(-20, 1));
    final translations = tester
        .widgetList<Transform>(find.byType(Transform))
        .map((widget) => widget.transform.getTranslation().x);
    expect(translations, [motion.offset.value.dx, motion.offset.value.dx]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(calls.last, 'cancel');
    expect(motion.offset.value, Offset.zero);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls.last, 'listen');
    await sample(3, 4);
    expect(motion.offset.value, Offset.zero);
    await mount(reduced: true);
    expect(calls.last, 'cancel');
    await mount(contrast: true);
    expect(calls, ['listen', 'cancel', 'listen', 'cancel']);
    await mount();
    expect(calls.last, 'listen');
    await motion.setEnabled(false);
    await tester.pump();
    expect(calls.last, 'cancel');
    await tester.pumpWidget(const SizedBox());
    await mount();
    expect(motion.enabled, isFalse);
    expect(calls.where((c) => c == 'listen'), hasLength(3));
    await motion.setEnabled(true);
    await tester.pump();
    expect(calls.last, 'listen');
    await tester.pumpWidget(const SizedBox());
    expect(calls.last, 'cancel');
  });
}

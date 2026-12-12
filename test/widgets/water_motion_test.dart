import 'package:alarm_clock/providers/water_motion.dart';
import 'package:alarm_clock/widgets/home_glass_background.dart';
import 'package:alarm_clock/widgets/flowing_water.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('local water colors blend across dawn, daylight, dusk and night', () {
    WaterLight at(int hour, [int minute = 0]) =>
        waterLightAt(DateTime(2026, 12, 13, hour, minute));
    expect(at(0), at(23, 59));
    expect(at(5, 30), (dawn: .5, dusk: 0.0, night: .5));
    expect(at(7).dawn, 1);
    expect(at(8, 30).dawn, .5);
    expect(at(12), daylight);
    expect(at(17).dusk, .5);
    expect(at(18).dusk, 1);
    expect(at(20), (dawn: 0.0, dusk: .5, night: .5));
    expect(at(21).night, 1);
  });

  testWidgets('flow and local time work independently of tilt and persist', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({WaterMotion.preference: false});
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var now = DateTime(2026, 12, 13, 8, 29);
    final water = WaterMotion(clock: () => now)..allowMotion(true);
    // Load preferences, then establish the tick origin before advancing time.
    await tester.pump();
    await tester.pump();
    expect(water.enabled, isFalse);
    expect(water.flow, isTrue);
    expect(water.followTime, isTrue);
    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(minutes: 1));
    expect(water.light.dawn, .5);
    expect(water.seconds.value, greaterThan(0));
    water.didChangeAppLifecycleState(AppLifecycleState.paused);
    now = DateTime(2026, 12, 13, 23);
    water.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(water.light.night, 1);
    await water.setFlow(false);
    expect(water.light.night, 1);
    expect(tester.hasRunningAnimations, isFalse);
    await water.setFollowTime(false);
    expect(water.light, daylight);
    water.dispose();
    final restored = WaterMotion(clock: () => now)..allowMotion(true);
    await tester.pump();
    expect(restored.flow, isFalse);
    expect(restored.followTime, isFalse);
    expect(restored.light, daylight);
    restored.dispose();
  });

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
    await motion.setFlow(false);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    await sample(0, 7);
    expect(motion.offset.value, Offset.zero);
    for (var i = 0; i < 24; i++) {
      await sample(25, -20);
      expect(motion.offset.value.dx.abs(), lessThanOrEqualTo(24));
      expect(motion.offset.value.dy.abs(), lessThanOrEqualTo(24));
    }
    expect(motion.offset.value.dx, closeTo(20, 1));
    expect(motion.offset.value.dy, closeTo(-20, 1));
    expect(
      tester
          .widgetList<FlowingWater>(find.byType(FlowingWater))
          .map((w) => w.motion),
      [motion, motion],
    );
    final peak = motion.swell;
    expect(peak, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(motion.swell, lessThan(peak));
    expect(motion.seconds.value, greaterThan(0));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(tester.hasRunningAnimations, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(calls.last, 'cancel');
    expect(motion.offset.value, Offset.zero);
    expect(motion.seconds.value, 0);
    expect(tester.hasRunningAnimations, isFalse);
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

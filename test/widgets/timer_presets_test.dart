import 'dart:ui' show Tristate;

import 'package:alarm_clock/providers/timer_provider.dart';
import 'package:alarm_clock/screens/timer_screen.dart';
import 'package:alarm_clock/widgets/timer_picker.dart';
import 'package:alarm_clock/widgets/timer_presets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _minutes = [1, 3, 5, 10, 15, 30];

Finder _preset(int minutes) =>
    find.widgetWithText(OutlinedButton, '$minutes分钟');

void main() {
  testWidgets('timer shows three equal columns at 390 dp', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final provider = TimerProvider();
    addTearDown(provider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: TimerScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final rects = _minutes
        .map((value) => tester.getRect(_preset(value)))
        .toList();
    expect(rects.map((r) => r.top).toSet(), hasLength(2));
    for (var i = 0; i < 3; i++) {
      expect(rects[i].left, rects[i + 3].left);
      expect(rects[i].width, closeTo(rects[0].width, 0.01));
    }
    for (final rect in rects) {
      expect(rect.width, greaterThanOrEqualTo(48));
      expect(rect.height, greaterThanOrEqualTo(48));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('large labels reflow without truncation or small tap targets', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: TimerPresets(
                currentDuration: const Duration(minutes: 30),
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      ),
    );

    final rows = <double>{};
    for (final value in _minutes) {
      final button = tester.getRect(_preset(value));
      final label = tester.getRect(find.text('$value分钟'));
      rows.add(button.top);
      expect(button.width, greaterThanOrEqualTo(48));
      expect(button.height, greaterThanOrEqualTo(48));
      expect(button.left, greaterThanOrEqualTo(20));
      expect(button.right, lessThanOrEqualTo(340));
      expect(label.left, greaterThan(button.left));
      expect(label.right, lessThan(button.right));
      expect(label.bottom, lessThan(button.bottom));
    }
    expect(rows.length, greaterThan(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('high contrast and reduced motion keep an explicit match', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(
              highContrast: true,
              disableAnimations: true,
            ),
            child: TimerPresets(
              currentDuration: const Duration(minutes: 15),
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    final normal = tester.widget<OutlinedButton>(_preset(10)).style!;
    final selected = tester.widget<OutlinedButton>(_preset(15)).style!;
    expect(normal.backgroundColor!.resolve({})!.a, 1);
    expect(
      selected.side!.resolve({})!.width,
      greaterThan(normal.side!.resolve({})!.width),
    );
    expect(selected.animationDuration, Duration.zero);
    expect(
      find.descendant(
        of: _preset(15),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets('dragging the mint band moves only the touched wheel', (
    tester,
  ) async {
    var picked = const Duration(hours: 2, minutes: 5, seconds: 10);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: TimerPicker(
                initial: picked,
                onChanged: (duration) => picked = duration,
              ),
            ),
          ),
        ),
      ),
    );
    for (var index = 0; index < 3; index++) {
      final before = [
        picked.inHours,
        picked.inMinutes % 60,
        picked.inSeconds % 60,
      ];
      await tester.timedDrag(
        find.byType(CupertinoPicker).at(index),
        const Offset(0, -70),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();
      final after = [
        picked.inHours,
        picked.inMinutes % 60,
        picked.inSeconds % 60,
      ];
      expect(after[index], isNot(before[index]));
      expect(after..removeAt(index), before..removeAt(index));
    }
  });

  testWidgets('preset, readout and three wheels share the exact duration', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final provider = TimerProvider();
    addTearDown(provider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: TimerScreen()),
      ),
    );
    await tester.pumpAndSettle();

    List<int> matches() => _minutes
        .where(
          (value) =>
              tester
                  .getSemantics(
                    find
                        .ancestor(
                          of: _preset(value),
                          matching: find.byType(MergeSemantics),
                        )
                        .first,
                  )
                  .flagsCollection
                  .isSelected ==
              Tristate.isTrue,
        )
        .toList();

    List<FixedExtentScrollController> controllers() => tester
        .widgetList<CupertinoPicker>(
          find.descendant(
            of: find.byType(TimerPicker),
            matching: find.byType(CupertinoPicker),
          ),
        )
        .map((picker) => picker.scrollController!)
        .toList();

    expect(matches(), [5]);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    for (final value in _minutes) {
      await tester.tap(_preset(value));
      await tester.pumpAndSettle();
      expect(matches(), [value]);
      final minutes = value.toString().padLeft(2, '0');
      expect(
        find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.value == '00:$minutes:00',
        ),
        findsOneWidget,
      );
      expect(controllers().map((c) => c.selectedItem), [0, value, 0]);
      expect(provider.remainingSeconds, value * 60);
      expect(provider.state, TimerState.idle);
    }

    controllers()[1].jumpToItem(7);
    await tester.pumpAndSettle();
    expect(matches(), isEmpty);
    expect(find.byIcon(Icons.check_rounded), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.value == '00:07:00',
      ),
      findsOneWidget,
    );
    expect(controllers().map((c) => c.selectedItem), [0, 7, 0]);

    controllers()[1].jumpToItem(5);
    await tester.pumpAndSettle();
    expect(matches(), [5]);
    controllers()[2].jumpToItem(1);
    await tester.pumpAndSettle();
    expect(matches(), isEmpty);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.value == '00:05:01',
      ),
      findsOneWidget,
    );
    expect(provider.remainingSeconds, 301);
  });
}

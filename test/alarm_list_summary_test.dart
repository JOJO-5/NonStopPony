import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alarm_clock/models/alarm_info.dart';
import 'package:alarm_clock/providers/alarm_provider.dart';
import 'package:alarm_clock/providers/schedule_provider.dart';
import 'package:alarm_clock/providers/stopwatch_provider.dart';
import 'package:alarm_clock/providers/timer_provider.dart';
import 'package:alarm_clock/screens/add_edit_alarm_screen.dart';
import 'package:alarm_clock/screens/alarm_list_screen.dart';
import 'package:alarm_clock/screens/home_screen.dart';
import 'package:alarm_clock/widgets/alarm_tile.dart';
import 'package:alarm_clock/widgets/repeat_picker.dart';

AlarmInfo makeAlarm({int id = 1, int hour = 7, int minute = 30}) =>
    AlarmInfo.create(
      id: id,
      hour: hour,
      minute: minute,
      repeatType: RepeatType.daily,
    );

DateTime upcoming(int hour, int minute) {
  final now = DateTime.now();
  var result = DateTime(now.year, now.month, now.day, hour, minute);
  if (!result.isAfter(now)) result = result.add(const Duration(days: 1));
  return result;
}

class FakeAlarmProvider extends AlarmProvider {
  List<AlarmInfo> value = [];
  AlarmInfo? updated;
  Future<DateTime?> Function(AlarmInfo alarm)? resolve;

  @override
  List<AlarmInfo> get alarms => List.unmodifiable(value);

  @override
  bool get loaded => true;

  @override
  Future<void> loadAlarms() async {}

  @override
  Future<void> updateAlarm(AlarmInfo alarm) async {
    updated = alarm;
  }

  @override
  Future<DateTime?> nextTrigger(AlarmInfo alarm, {overrides}) {
    return resolve?.call(alarm) ?? Future.value();
  }
}

class FakeScheduleProvider extends ScheduleProvider {
  @override
  bool get loaded => true;
}

class _PushObserver extends NavigatorObserver {
  int pushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
  }
}

Future<void> pumpScreen(
  WidgetTester tester,
  FakeAlarmProvider alarms, {
  Size size = const Size(360, 800),
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AlarmProvider>.value(value: alarms),
        ChangeNotifierProvider<ScheduleProvider>.value(
          value: FakeScheduleProvider(),
        ),
      ],
      child: const MaterialApp(home: AlarmListScreen()),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('shows the scheduler trigger time instead of alarm defaults', (
    tester,
  ) async {
    final provider = FakeAlarmProvider()..value = [makeAlarm()];
    provider.resolve = (_) async => upcoming(8, 45);
    await pumpScreen(tester, provider);
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('08:45'), findsOneWidget);
    expect(find.text('07:30'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('refreshes the summary after provider notification', (
    tester,
  ) async {
    final provider = FakeAlarmProvider()..value = [makeAlarm()];
    provider.resolve = (_) async => upcoming(8, 30);
    await pumpScreen(tester, provider);
    await tester.pump(const Duration(milliseconds: 50));
    provider.resolve = (_) async => upcoming(9, 30);
    provider.notifyListeners();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('09:30'), findsOneWidget);
  });

  testWidgets('ignores a delayed result from an earlier refresh', (
    tester,
  ) async {
    final oldResult = Completer<DateTime?>();
    final provider = FakeAlarmProvider()..value = [makeAlarm()];
    provider.resolve = (_) => oldResult.future;
    await pumpScreen(tester, provider);
    await tester.pump(const Duration(milliseconds: 30));
    provider.resolve = (_) async => upcoming(9, 30);
    provider.notifyListeners();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('09:30'), findsOneWidget);
    oldResult.complete(DateTime.now().add(const Duration(hours: 1)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('09:30'), findsOneWidget);
  });

  testWidgets('distinguishes scheduler error from no upcoming alarm', (
    tester,
  ) async {
    final provider = FakeAlarmProvider()..value = [makeAlarm()];
    provider.resolve = (_) async => throw StateError('unavailable');
    await pumpScreen(tester, provider);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('暂时无法获取下次响铃时间'), findsOneWidget);

    provider.value = [];
    provider.resolve = null;
    provider.notifyListeners();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('暂无待响铃闹钟'), findsOneWidget);
  });

  Future<void> pumpNarrowHome(
    WidgetTester tester, {
    double textScale = 1,
    NavigatorObserver? observer,
    FakeAlarmProvider? provider,
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.padding = const FakeViewPadding(top: 72, bottom: 72);
    tester.view.viewPadding = tester.view.padding;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AlarmProvider>(
            create: (_) => provider ?? FakeAlarmProvider(),
          ),
          ChangeNotifierProvider<ScheduleProvider>(
            create: (_) => FakeScheduleProvider(),
          ),
          ChangeNotifierProvider(create: (_) => TimerProvider()),
          ChangeNotifierProvider(create: (_) => StopwatchProvider()),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          navigatorObservers: [if (observer != null) observer],
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('empty home fits a 360 × 640 dp phone with system bars', (
    tester,
  ) async {
    await pumpNarrowHome(tester);
    expect(find.text('还没有闹钟'), findsOneWidget);
    expect(find.text('暂无待响铃闹钟'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '200% text keeps the empty-state add button reachable by scrolling',
    (tester) async {
      final observer = _PushObserver();
      await pumpNarrowHome(tester, textScale: 2, observer: observer);
      final title = tester.element(find.text('战马闹钟'));
      expect(MediaQuery.textScalerOf(title).scale(23), 46);
      expect(tester.takeException(), isNull);

      final emptyState = find.ancestor(
        of: find.text('还没有闹钟'),
        matching: find.byType(Scrollable),
      );
      final add = find.descendant(of: emptyState, matching: find.text('添加闹钟'));
      final position = tester.state<ScrollableState>(emptyState).position;
      expect(position.maxScrollExtent, greaterThan(0));
      await tester.drag(emptyState, Offset(0, -position.maxScrollExtent - 40));
      await tester.pumpAndSettle();
      expect(add.hitTestable(), findsOneWidget);
      final beforeTap = observer.pushes;
      await tester.tap(add);
      expect(observer.pushes, beforeTap + 1);
    },
  );
  testWidgets('360 dp edit page wraps the weekdays and preserves selection', (
    tester,
  ) async {
    final provider = FakeAlarmProvider()..value = [makeAlarm()];
    await pumpNarrowHome(tester, provider: provider);
    await tester.tap(find.byType(AlarmTile));
    await tester.pumpAndSettle();
    expect(find.byType(AddEditAlarmScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    final picker = find.byType(RepeatPicker);
    final workdays = find.descendant(of: picker, matching: find.text('工作日'));
    final monday = find.descendant(of: picker, matching: find.text('一'));
    final sunday = find.descendant(of: picker, matching: find.text('日'));
    await tester.ensureVisible(workdays);
    await tester.pumpAndSettle();
    await tester.tap(workdays);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(sunday).dy,
      greaterThan(tester.getTopLeft(monday).dy),
    );

    await tester.ensureVisible(sunday);
    await tester.pumpAndSettle();
    expect(sunday.hitTestable(), findsOneWidget);
    await tester.tap(sunday);
    await tester.pumpAndSettle();
    final save = find.text('保存');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(provider.updated?.weekdays, [1, 2, 3, 4, 5, 7]);
    expect(provider.updated?.repeatType, RepeatType.custom);
    expect(provider.updated?.id, 1);
  });
}

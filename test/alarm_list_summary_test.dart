import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPicker;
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
import 'package:alarm_clock/screens/alarm_fullscreen_screen.dart';
import 'package:alarm_clock/screens/home_screen.dart';
import 'package:alarm_clock/widgets/alarm_tile.dart';
import 'package:alarm_clock/widgets/repeat_picker.dart';
import 'package:alarm_clock/widgets/dial_interface.dart';
import 'package:alarm_clock/widgets/content_surface.dart';
import 'package:alarm_clock/widgets/glass_selection.dart';
import 'package:alarm_clock/widgets/home_glass_background.dart';
import 'package:alarm_clock/widgets/tasks/math_challenge.dart';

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
  int? toggledId;
  Future<DateTime?> Function(AlarmInfo alarm)? resolve;

  @override
  List<AlarmInfo> get alarms => List.unmodifiable(value);

  @override
  bool get loaded => true;

  @override
  Future<void> loadAlarms() async {}

  @override
  Future<void> addAlarm(AlarmInfo alarm) async {
    value.add(alarm.copyWith(id: value.length + 1));
    notifyListeners();
  }

  @override
  Future<void> updateAlarm(AlarmInfo alarm) async {
    updated = alarm;
  }

  @override
  Future<void> toggleAlarm(int id) async {
    toggledId = id;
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

    provider.resolve = null;
    provider.notifyListeners();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('暂无待响铃闹钟'), findsOneWidget);

    provider.value = [];
    provider.notifyListeners();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('还没有闹钟'), findsOneWidget);
  });

  Future<void> pumpNarrowHome(
    WidgetTester tester, {
    double textScale = 1,
    bool reduceMotion = false,
    bool highContrast = false,
    Size size = const Size(360, 640),
    NavigatorObserver? observer,
    FakeAlarmProvider? provider,
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = size * 3;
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
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduceMotion,
              highContrast: highContrast,
            ),
            child: child!,
          ),
          navigatorObservers: [if (observer != null) observer],
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Saturday wheel keeps edits across collapse and save', (
    tester,
  ) async {
    final provider = FakeAlarmProvider()
      ..value = [
        AlarmInfo.create(
          id: 1,
          hour: 7,
          minute: 30,
          repeatType: RepeatType.singleRest,
          saturdayHour: 8,
          saturdayMinute: 30,
        ),
      ];
    await pumpNarrowHome(tester, provider: provider);
    await tester.ensureVisible(find.byType(AlarmTile));
    await tester.tap(find.byType(AlarmTile));
    await tester.pumpAndSettle();
    Future<void> expand() async {
      final title = find.text('周六时间');
      await tester.ensureVisible(title);
      await tester.tap(title);
      await tester.pumpAndSettle();
    }

    await expand();
    FixedExtentScrollController minutes() => tester
        .widget<CupertinoPicker>(find.byType(CupertinoPicker).last)
        .scrollController!;
    minutes().jumpToItem(45);
    await tester.pumpAndSettle();
    await expand();
    expect(find.text('08:45'), findsOneWidget);
    await expand();
    expect(minutes().selectedItem, 45);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(provider.updated?.saturdayMinute, 45);
    expect(provider.updated?.minute, 30);
    expect(provider.updated?.repeatType, RepeatType.singleRest);
  });
  testWidgets(
    'Android readouts stay outside the overscroll filter',
    (tester) async {
      await pumpNarrowHome(tester);
      for (final label in ['闹钟', '计时', '秒表']) {
        await tester.tap(find.text(label).hitTestable());
        await tester.pumpAndSettle();
        final panel = find.byType(GlassPanel);
        expect(panel, findsOneWidget);
        final drag = await tester.startGesture(tester.getCenter(panel));
        await drag.moveBy(const Offset(0, 90));
        await tester.pump(const Duration(milliseconds: 80));
        expect(
          find.ancestor(
            of: panel,
            matching: find.byType(StretchingOverscrollIndicator),
          ),
          findsNothing,
        );
        await drag.up();
        await tester.pumpAndSettle();
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('timer start is fully above the dock at maximum scroll at 200%', (
    tester,
  ) async {
    await pumpNarrowHome(tester, textScale: 2);
    await tester.tap(find.text('计时').hitTestable());
    await tester.pumpAndSettle();
    final list = find.byType(ListView);
    final scroll = tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        )
        .position;
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(scroll.extentAfter, closeTo(0, 0.1));
    final start = find.widgetWithText(FilledButton, '开始计时');
    final rect = tester.getRect(start);
    final shell = tester
        .widgetList<Scaffold>(find.byType(Scaffold))
        .singleWhere((scaffold) => scaffold.bottomNavigationBar != null);
    final dock = tester.getRect(find.byWidget(shell.bottomNavigationBar!));
    expect(rect.top, greaterThan(24));
    expect(rect.bottom, lessThanOrEqualTo(dock.top - 12));
    expect(start.hitTestable(at: const Alignment(0, .85)), findsOneWidget);
    await tester.tapAt(rect.bottomCenter - const Offset(0, 8));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('暂停'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('empty home fits a 360 × 640 dp phone with system bars', (
    tester,
  ) async {
    await pumpNarrowHome(tester);
    expect(find.text('还没有闹钟'), findsOneWidget);
    expect(find.text('添加闹钟').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('200% text keeps the empty-state add button visible and usable', (
    tester,
  ) async {
    final observer = _PushObserver();
    await pumpNarrowHome(tester, textScale: 2, observer: observer);
    final title = tester.element(find.text('战马闹钟'));
    expect(MediaQuery.textScalerOf(title).scale(23), 46);
    expect(tester.takeException(), isNull);

    final add = find.text('添加闹钟');
    expect(add.hitTestable(), findsOneWidget);
    final beforeTap = observer.pushes;
    await tester.tap(add);
    expect(observer.pushes, beforeTap + 1);
  });

  FakeAlarmProvider previewAlarms() => FakeAlarmProvider()
    ..value = [
      makeAlarm(
        hour: 7,
        minute: 0,
      ).copyWith(label: '工作日起床', repeatType: RepeatType.weekdays),
      makeAlarm(id: 2, hour: 8, minute: 30).copyWith(
        label: '周末起床',
        repeatType: RepeatType.weekends,
        isEnabled: false,
      ),
    ]
    ..resolve = (_) async => upcoming(7, 0);

  testWidgets(
    'large text separates the countdown and keeps the toggle below the time',
    (tester) async {
      final alarms = previewAlarms()
        ..resolve = (_) async => DateTime.now().add(const Duration(hours: 2));
      await pumpNarrowHome(
        tester,
        textScale: 2,
        reduceMotion: true,
        provider: alarms,
      );
      final countdown = find.textContaining('还有');
      expect(countdown, findsOneWidget);
      expect(tester.widget<Text>(countdown).data, startsWith('还有'));
      final toggle = find
          .descendant(
            of: find.byType(AlarmListScreen),
            matching: find.byType(Switch),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('工作日起床'),
        100,
        scrollable: find.descendant(
          of: find.byType(AlarmListScreen),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(toggle).dy,
        greaterThan(tester.getBottomLeft(find.text('工作日起床')).dy),
      );
      expect(toggle.hitTestable(), findsOneWidget);
      await tester.tap(toggle);
      expect(alarms.toggledId, 1);
      expect(find.byType(AddEditAlarmScreen), findsNothing);
    },
  );

  testWidgets('390 × 844 dp shows the next ring, both alarms and add', (
    tester,
  ) async {
    final alarms = previewAlarms();
    await pumpNarrowHome(tester, size: const Size(390, 844), provider: alarms);
    final summary = find.text('下一次响铃');
    final active = find.text('工作日起床');
    final inactive = find.text('周末起床');
    expect(find.text('07:00'), findsNWidgets(2));
    expect(find.text('添加闹钟').hitTestable(), findsOneWidget);
    expect(
      tester.getTopLeft(summary).dy,
      lessThan(tester.getTopLeft(active).dy),
    );
    expect(active.hitTestable(), findsOneWidget);
    expect(inactive.hitTestable(), findsOneWidget);
    final activeSwitch = find.descendant(
      of: find.byType(AlarmTile).first,
      matching: find.byType(Switch),
    );
    expect(tester.getSize(activeSwitch).height, greaterThanOrEqualTo(48));
    await tester.tap(activeSwitch);
    expect(alarms.toggledId, 1);
    expect(find.byType(AddEditAlarmScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'saving an alarm keeps the confirmation outside the dock filter',
    (tester) async {
      final provider = FakeAlarmProvider();
      await pumpNarrowHome(
        tester,
        size: const Size(390, 844),
        provider: provider,
      );
      await tester.tap(find.text('添加闹钟'));
      await tester.pumpAndSettle();
      final save = find.text('保存');
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(provider.alarms, hasLength(1));
      expect(provider.alarms.single.repeatType, RepeatType.once);
      expect(provider.alarms.single.weekdays, isEmpty);
      expect(provider.alarms.single.isEnabled, isTrue);
      final confirmation = find.text('闹钟已保存');
      expect(confirmation.hitTestable(), findsOneWidget);
      final selection = find.byType(GlassSelection);
      final dockCrop = find.byType(AmbientGlassTexture).last;
      expect(find.byType(AmbientGlassTexture), findsNWidgets(2));
      expect(
        find.descendant(of: dockCrop, matching: find.byType(Text)),
        findsNothing,
      );
      expect(
        find.descendant(of: selection, matching: find.byType(Text)),
        findsNothing,
      );
      expect(
        find.descendant(of: selection, matching: find.byType(Icon)),
        findsNothing,
      );

      final initialPosition = tester.getCenter(selection);
      expect(
        tester.getBottomLeft(confirmation).dy,
        lessThanOrEqualTo(tester.getTopLeft(selection).dy),
      );
      await tester.tap(find.text('计时').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('倒计时'), findsOneWidget);
      expect(confirmation.hitTestable(), findsOneWidget);
      expect(tester.getCenter(selection).dx, greaterThan(initialPosition.dx));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '360 dp at 200% can scroll the last alarm above the opaque dock',
    (tester) async {
      await pumpNarrowHome(
        tester,
        textScale: 2,
        reduceMotion: true,
        highContrast: true,
        provider: previewAlarms(),
      );
      expect(find.text('添加闹钟').hitTestable(), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(GlassSelection),
          matching: find.byType(ImageFiltered),
        ),
        findsNothing,
      );
      final list = find.descendant(
        of: find.byType(AlarmListScreen),
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(list).position;
      expect(position.maxScrollExtent, greaterThan(0));
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      final lastAlarm = find.text('周末起床');
      final dock = find.ancestor(
        of: find.text('秒表'),
        matching: find.byType(SafeArea),
      );
      expect(lastAlarm.hitTestable(), findsOneWidget);
      expect(
        tester.getBottomLeft(lastAlarm).dy,
        lessThan(tester.getTopLeft(dock).dy),
      );
      expect(tester.takeException(), isNull);
    },
  );
  for (final scale in [1.5, 2.0]) {
    testWidgets(
      '360 dp edit page at ${(scale * 100).round()}% wraps weekdays and preserves selection',
      (tester) async {
        final provider = FakeAlarmProvider()..value = [makeAlarm()];
        await pumpNarrowHome(tester, textScale: scale, provider: provider);
        await tester.ensureVisible(find.byType(AlarmTile));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(AlarmTile));
        await tester.pumpAndSettle();
        expect(find.byType(AddEditAlarmScreen), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('重复'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('重复'));
        await tester.pumpAndSettle();
        final picker = find.byType(RepeatPicker);
        final workdays = find.descendant(
          of: picker,
          matching: find.text('工作日'),
        );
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
      },
    );
  }

  testWidgets(
    'glass stretches in the tap direction and settles after retargeting',
    (tester) async {
      await pumpNarrowHome(tester);
      final capsule = find.byType(GlassSelection);
      final initial = tester.getRect(capsule);
      final timer = find.text('计时').hitTestable();
      final timerPosition = tester.getCenter(timer);

      await tester.tap(timer);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final rightFlow = tester.getRect(capsule);
      expect(rightFlow.center.dx, greaterThan(initial.center.dx));
      expect(rightFlow.width, greaterThan(initial.width + 10));
      expect(tester.widget<GlassSelection>(capsule).flow, greaterThan(0));
      expect(tester.getCenter(timer), timerPosition);

      await tester.tap(find.text('闹钟').hitTestable());
      await tester.pump();
      expect(
        tester.getRect(capsule).center.dx,
        closeTo(rightFlow.center.dx, 1),
      );
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.getRect(capsule).center.dx, lessThan(rightFlow.center.dx));
      expect(tester.widget<GlassSelection>(capsule).flow, lessThan(0));
      await tester.pump(const Duration(milliseconds: 190));
      expect(tester.getRect(capsule), initial);
      expect(tester.widget<GlassSelection>(capsule).flow, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('high contrast slides an opaque capsule without deformation', (
    tester,
  ) async {
    await pumpNarrowHome(tester, highContrast: true);
    expect(find.byType(HomeGlassBackground), findsNothing);
    final capsule = find.byType(GlassSelection);
    final initial = tester.getRect(capsule);
    await tester.tap(find.text('计时').hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getRect(capsule).center.dx, greaterThan(initial.center.dx));
    expect(tester.getSize(capsule).width, closeTo(initial.width, 0.01));
    expect(tester.widget<GlassSelection>(capsule).flow, 0);
    expect(
      find.descendant(of: capsule, matching: find.byType(ImageFiltered)),
      findsNothing,
    );
    await tester.pumpAndSettle();
  });

  testWidgets('the same stationary glass spans the main tabs and the dock', (
    tester,
  ) async {
    await pumpNarrowHome(
      tester,
      size: const Size(390, 844),
      provider: previewAlarms(),
    );
    final glass = find.byType(HomeGlassBackground);
    final original = tester.getRect(glass);
    final element = tester.element(glass);
    expect(original.size, const Size(390, 844));
    expect(find.byType(AmbientGlassTexture), findsNWidgets(2));
    expect(find.text('工作日起床').hitTestable(), findsOneWidget);
    await tester.tapAt(const Offset(335, 660));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);

    for (final label in ['日程', '计时', '秒表', '设置', '闹钟']) {
      await tester.tap(find.widgetWithText(InkWell, label).hitTestable());
      await tester.pumpAndSettle();
      expect(tester.element(glass), same(element));
      expect(tester.getRect(glass), original);
      expect(find.byType(AmbientGlassTexture), findsNWidgets(2));
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
    }
    expect(find.text('工作日起床').hitTestable(), findsOneWidget);
  });

  testWidgets(
    'reduced motion jumps to Settings without a running lens ticker',
    (tester) async {
      await pumpNarrowHome(
        tester,
        size: const Size(390, 844),
        reduceMotion: true,
      );
      final glass = tester.element(find.byType(HomeGlassBackground));
      final settings = find.widgetWithText(InkWell, '设置').hitTestable();
      final center = tester.getCenter(settings).dx;
      await tester.tap(settings);
      await tester.pump();
      final selection = find.byType(GlassSelection);
      expect(tester.getCenter(selection).dx, closeTo(center, 1));
      expect(tester.widget<GlassSelection>(selection).flow, 0);
      // The existing InkWell splash can still be running. Check the position
      // again during the window where the dock lens would normally travel.
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.getCenter(selection).dx, closeTo(center, 1));
      expect(tester.widget<GlassSelection>(selection).flow, 0);
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.text('精确闹钟权限'), findsOneWidget);
      expect(tester.element(find.byType(HomeGlassBackground)), same(glass));
    },
  );

  testWidgets('tab navigation and timing controls remain usable at 200%', (
    tester,
  ) async {
    await pumpNarrowHome(tester, textScale: 2, reduceMotion: true);

    Future<void> openTab(String label) async {
      final tab = find.text(label).hitTestable();
      expect(tab, findsOneWidget);
      final tabCenter = tester.getCenter(tab).dx;
      await tester.tap(tab);
      await tester.pump();
      final capsule = find.byType(GlassSelection);
      expect(tester.getCenter(capsule).dx, closeTo(tabCenter, 1));
      expect(tester.widget<GlassSelection>(capsule).flow, 0);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await openTab('日程');
    expect(find.text('工作与休息'), findsOneWidget);
    await tester.tap(find.byTooltip('下个月'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await openTab('计时');
    final preset = find.text('1分钟');
    await tester.ensureVisible(preset);
    await tester.pumpAndSettle();
    await tester.tap(preset);
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.value == '00:01:00',
      ),
      findsOneWidget,
    );

    await openTab('秒表');
    expect(find.byType(DialPlate), findsOneWidget);
    await tester.tap(find.text('开始'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('计次').hitTestable(), findsOneWidget);
    await tester.tap(find.text('停止'));
    await tester.pumpAndSettle();
    expect(find.text('继续'), findsOneWidget);

    await openTab('设置');
    expect(find.text('响铃权限'), findsOneWidget);
    await tester.ensureVisible(find.text('精确闹钟权限'));
    await tester.pumpAndSettle();
    expect(find.text('精确闹钟权限').hitTestable(), findsOneWidget);
    expect(find.text('打开系统应用设置'), findsNothing);
    await tester.ensureVisible(find.text('响铃排障'));
    await tester.tap(find.text('响铃排障'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('打开系统应用设置'));
    await tester.pumpAndSettle();
    expect(find.text('打开系统应用设置').hitTestable(), findsOneWidget);
    await tester.ensureVisible(find.text('关于战马闹钟'));
    await tester.tap(find.text('关于战马闹钟'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('about-logo')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lock screen keeps separate labelled actions at 200%', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(1080, 1920);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: const AlarmFullScreenScreen(alarmId: 1, label: '工作日早起闹钟'),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final snooze = find.widgetWithText(DialAction, '稍后提醒');
    final stop = find.widgetWithText(DialAction, '关闭闹钟');
    await tester.ensureVisible(snooze);
    expect(snooze.hitTestable(), findsOneWidget);
    await tester.ensureVisible(stop);
    expect(stop.hitTestable(), findsOneWidget);
    expect(
      tester.getTopLeft(stop).dy,
      greaterThan(tester.getTopLeft(snooze).dy),
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('math dismissal still requires three correct answers', (
    tester,
  ) async {
    var dismissals = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MathChallenge(onSolved: () => dismissals++)),
      ),
    );
    final question = RegExp(r'(\d+) \+ (\d+) = \?');
    final field = find.byType(TextField);
    await tester.enterText(field, '0');
    await tester.pump();
    expect(dismissals, 0);

    for (var solved = 0; solved < 3; solved++) {
      final data = tester.widget<Text>(find.textContaining(question)).data!;
      final match = question.firstMatch(data)!;
      final answer = int.parse(match.group(1)!) + int.parse(match.group(2)!);
      await tester.enterText(field, '$answer');
      await tester.pump();
      expect(dismissals, solved == 2 ? 1 : 0);
    }
  });
}

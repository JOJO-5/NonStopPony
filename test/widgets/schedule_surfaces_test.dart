import 'package:alarm_clock/models/week_schedule.dart';
import 'package:alarm_clock/providers/schedule_provider.dart';
import 'package:alarm_clock/screens/settings_screen.dart';
import 'package:alarm_clock/utils/date_utils.dart';
import 'package:alarm_clock/widgets/week_schedule_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Schedule extends ScheduleProvider {
  @override
  bool get loaded => true;

  @override
  WeekType resolveWeekType(int year, int month, int weekOfMonth) =>
      overrides.isEmpty
      ? autoWeekType(DateTime.now())
      : overrides.single.weekType;

  @override
  Future<void> setOverride(
    int year,
    int month,
    int weekOfMonth,
    WeekType weekType, {
    int? weekIndex,
  }) async {
    overrides
      ..clear()
      ..add(
        WeekSchedule(
          year: year,
          month: month,
          weekOfMonth: weekOfMonth,
          weekType: weekType,
          weekIndex: weekIndex ?? 1,
        ),
      );
    notifyListeners();
  }

  @override
  Future<void> removeOverride(int year, int month, int weekOfMonth) async {
    overrides.clear();
    notifyListeners();
  }
}

void main() {
  testWidgets('settings separate automatic, manual and matching overrides', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final schedule = _Schedule();
    addTearDown(schedule.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ScheduleProvider>.value(
        value: schedule,
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('当前周'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('当前周'));
    await tester.pumpAndSettle();
    final single = autoWeekType(DateTime.now()) == WeekType.single;
    final automatic = single ? '单休周' : '双休周';
    final other = single ? '双休周' : '单休周';
    expect(find.textContaining(automatic), findsOneWidget);
    expect(find.text('自动排班'), findsOneWidget);

    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pumpAndSettle();
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tap(other);
    expect(find.text('手动设置 · 自动为$automatic'), findsOneWidget);
    expect(find.textContaining(other), findsOneWidget);
    await tap(automatic);
    expect(find.text('手动设置 · 与自动一致'), findsOneWidget);
    expect(find.textContaining(automatic), findsOneWidget);
    await tap('清除');
    expect(find.text('自动排班'), findsOneWidget);
    expect(find.text('清除'), findsNothing);
  });

  testWidgets('a six-week month scrolls and opens weeks five and six at 200%', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final schedule = _Schedule();
    addTearDown(schedule.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: WeekScheduleCalendar(
              year: 2026,
              month: 8,
              provider: schedule,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final week in [5, 6]) {
      final title = find.text('第$week周');
      await tester.ensureVisible(title);
      await tester.pumpAndSettle();
      await tester.tap(title.hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('第$week周 日程设置'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}

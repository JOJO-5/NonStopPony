import 'dart:async';

import 'package:alarm_clock/providers/schedule_provider.dart';
import 'package:alarm_clock/screens/settings_screen.dart';
import 'package:alarm_clock/widgets/exact_alarm_permission_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  final button = find.byType(OutlinedButton);
  const channel = MethodChannel('com.example.alarm_clock/settings');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> load(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: ExactAlarmPermissionTile())),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows available without asking for permission', (tester) async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return true;
    });
    await load(tester);
    expect(find.textContaining('已可用'), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(calls, everyElement('canScheduleExactAlarms'));
    expect(calls.length, 2);
  });

  testWidgets('opens Android settings and refreshes on resume', (tester) async {
    var available = false;
    var requests = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'canScheduleExactAlarms') return available;
      requests++;
      return true;
    });
    await load(tester);
    expect(find.textContaining('未授权'), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(requests, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    available = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.textContaining('已可用'), findsOneWidget);
    expect(find.textContaining('闹钟和提醒'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('missing settings entry is explained without fake success', (
    tester,
  ) async {
    messenger.setMockMethodCallHandler(channel, (call) async => false);
    await load(tester);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.textContaining('闹钟和提醒'), findsOneWidget);
    expect(find.textContaining('未授权'), findsOneWidget);
  });

  testWidgets(
    'shows manual instructions when the system never leaves the app',
    (tester) async {
      var requests = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'canScheduleExactAlarms') return false;
        requests++;
        return true;
      });
      await load(tester);
      await tester.tap(button);
      await tester.pump();
      expect(requests, 1);
      expect(find.textContaining('闹钟和提醒'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
      expect(find.textContaining('闹钟和提醒'), findsOneWidget);
    },
  );

  testWidgets('ignores another tap while opening or refreshing', (
    tester,
  ) async {
    final launch = Completer<bool>();
    final refresh = Completer<bool>();
    var requests = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'canScheduleExactAlarms') {
        return requests == 0 ? false : refresh.future;
      }
      requests++;
      return launch.future;
    });
    await load(tester);
    final tap = tester.widget<OutlinedButton>(button).onPressed!;
    await tester.tap(button);
    tap();
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    launch.complete(true);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    tap();
    expect(requests, 1);
    expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    refresh.complete(false);
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
  });

  testWidgets(
    'settings notification button requests only notification permission',
    (tester) async {
      const notificationChannel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final calls = <String>[];
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      SharedPreferences.setMockInitialValues({});
      messenger.setMockMethodCallHandler(channel, (_) async => false);
      messenger.setMockMethodCallHandler(notificationChannel, (call) async {
        calls.add(call.method);
        return true;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(notificationChannel, null);
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<ScheduleProvider>(
          create: (_) => _LoadedScheduleProvider(),
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('响铃排障'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('响铃排障'));
      await tester.pumpAndSettle();
      final notificationButton = find.ancestor(
        of: find.text('通知权限'),
        matching: find.byType(TextButton),
      );
      await tester.ensureVisible(notificationButton);
      await tester.pumpAndSettle();
      await tester.tap(notificationButton);
      await tester.pumpAndSettle();
      expect(calls, ['requestNotificationsPermission']);
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgets('a channel failure is not shown as denied', (tester) async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'unavailable');
    });
    await load(tester);
    expect(find.textContaining('无法检测'), findsOneWidget);
    expect(find.textContaining('未授权'), findsNothing);
  });
}

class _LoadedScheduleProvider extends ScheduleProvider {
  @override
  bool get loaded => true;
}

import 'package:alarm_clock/widgets/exact_alarm_permission_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.example.alarm_clock/settings');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> load(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ExactAlarmPermissionTile())),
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
    await tester.tap(find.text('精确闹钟权限'));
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
    await tester.tap(find.text('精确闹钟权限'));
    await tester.pumpAndSettle();
    expect(requests, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    available = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.textContaining('已可用'), findsOneWidget);
  });

  testWidgets('missing settings entry is explained without fake success',
      (tester) async {
    messenger.setMockMethodCallHandler(channel, (call) async => false);
    await load(tester);
    await tester.tap(find.text('精确闹钟权限'));
    await tester.pumpAndSettle();
    expect(find.textContaining('未找到系统授权页面'), findsOneWidget);
    expect(find.textContaining('未授权'), findsOneWidget);
  });

  testWidgets('a channel failure is not shown as denied', (tester) async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'unavailable');
    });
    await load(tester);
    expect(find.textContaining('无法检测'), findsOneWidget);
    expect(find.textContaining('未授权'), findsNothing);
  });
}

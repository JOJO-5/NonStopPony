import 'package:alarm_clock/services/alarm_notification_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.example.alarm_clock/alarm_scheduler');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  for (final mode in ['exact', 'inexact']) {
    test('reports the native $mode result for the requested instant', () async {
      final planned = DateTime(2026, 12, 11, 7);
      final messages = <String?>[];
      final originalPrint = debugPrint;
      debugPrint = (message, {wrapWidth}) => messages.add(message);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() {
        debugPrint = originalPrint;
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(channel, null);
      });
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'scheduleExactAlarm');
        expect(call.arguments['epochMillis'], planned.millisecondsSinceEpoch);
        return mode;
      });
      await AlarmNotificationService().scheduleAlarmNotification(
        alarmId: 42,
        title: 'alarm',
        body: '',
        scheduledDate: planned,
      );
      expect(messages, contains('Scheduled alarm 42 via AlarmManager at '
          '$planned (mode=$mode)'));
    });
  }
}

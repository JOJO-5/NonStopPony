import 'dart:io';

import 'package:alarm_clock/main.dart' show alarmRescheduleMain;
import 'package:alarm_clock/models/alarm_info.dart';
import 'package:alarm_clock/services/alarm_storage_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  AndroidFlutterLocalNotificationsPlugin.registerWith();

  const workerChannel = MethodChannel('com.example.alarm_clock/boot_receiver');
  const alarmChannel = MethodChannel('com.example.alarm_clock/alarm_scheduler');
  const notificationChannel = MethodChannel(
    'dexterous.com/flutter/local_notifications',
  );
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final completions = <Object?>[];
  final scheduled = <int>[];

  setUp(() async {
    final directory = await Directory.systemTemp.createTemp('alarm_worker');
    await databaseFactory.setDatabasesPath(directory.path);
    addTearDown(() => directory.delete(recursive: true));
    completions.clear();
    scheduled.clear();
    messenger.setMockMethodCallHandler(workerChannel, (call) async {
      expect(call.method, 'rescheduleComplete');
      completions.add(call.arguments);
      return null;
    });
    messenger.setMockMethodCallHandler(alarmChannel, (call) async {
      expect(call.method, 'scheduleExactAlarm');
      scheduled.add(call.arguments['alarmId'] as int);
      return 'exact';
    });
    messenger.setMockMethodCallHandler(notificationChannel, (call) async {
      switch (call.method) {
        case 'initialize':
          return true;
        case 'createNotificationChannel':
          return null;
        case 'getNotificationAppLaunchDetails':
          return {'notificationLaunchedApp': false};
        default:
          fail('Unexpected notification call: ${call.method}');
      }
    });
  });

  tearDown(() {
    for (final channel in [workerChannel, alarmChannel, notificationChannel]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
  });

  test(
    'background entry point initializes a clean database without UI',
    () async {
      await alarmRescheduleMain(['-1']);
      expect(completions, [true]);
      expect(AlarmStorageService.database.isOpen, isFalse);
      await AlarmStorageService.init();
      try {
        expect(await AlarmStorageService.getAll(), isEmpty);
      } finally {
        await AlarmStorageService.close();
      }
    },
  );

  test(
    'boot and dismiss use the same stored alarms and close only the worker connection',
    () async {
      await AlarmStorageService.init();
      final foreground = AlarmStorageService.database;
      addTearDown(foreground.close);
      final once = await AlarmStorageService.insert(
        AlarmInfo.create(hour: 7, minute: 0, repeatType: RepeatType.once),
      );
      final daily = await AlarmStorageService.insert(
        AlarmInfo.create(hour: 7, minute: 0, repeatType: RepeatType.daily),
      );
      final disabled = await AlarmStorageService.insert(
        AlarmInfo.create(hour: 8, minute: 0, isEnabled: false),
      );

      await alarmRescheduleMain([once.toString()]);
      expect(completions, [true]);
      expect(foreground.isOpen, isTrue);
      expect(
        await foreground.query('alarms', where: 'id = ?', whereArgs: [once]),
        [containsPair('isEnabled', 0)],
      );

      await alarmRescheduleMain([daily.toString()]);
      await alarmRescheduleMain(['-1']);
      expect(completions, [true, true, true]);
      expect(scheduled, [daily, daily]);
      expect(foreground.isOpen, isTrue);
      expect(
        await foreground.query(
          'alarms',
          where: 'id = ?',
          whereArgs: [disabled],
        ),
        [containsPair('isEnabled', 0)],
      );
    },
  );
  test(
    'background entry point upgrades the existing database in place',
    () async {
      await AlarmStorageService.init();
      final id = await AlarmStorageService.insert(
        AlarmInfo.create(hour: 7, minute: 30, isEnabled: false),
      );
      final version4 = AlarmStorageService.database;
      try {
        await version4.execute('ALTER TABLE alarms DROP COLUMN saturdayHour');
        await version4.execute('ALTER TABLE alarms DROP COLUMN saturdayMinute');
        await version4.setVersion(4);
      } finally {
        await version4.close();
      }

      await alarmRescheduleMain(['-1']);
      expect(completions, [true]);
      await AlarmStorageService.init();
      try {
        expect(await AlarmStorageService.database.getVersion(), 5);
        final alarm = (await AlarmStorageService.getById(id))!;
        expect(alarm.isEnabled, isFalse);
        expect((alarm.hour, alarm.minute), (7, 30));
        expect((alarm.saturdayHour, alarm.saturdayMinute), (7, 30));
      } finally {
        await AlarmStorageService.close();
      }
    },
  );
}

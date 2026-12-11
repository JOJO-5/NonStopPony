import 'dart:io';

import 'package:alarm_clock/models/alarm_info.dart';
import 'package:alarm_clock/screens/alarm_fullscreen_screen.dart';
import 'package:alarm_clock/services/alarm_storage_service.dart';
import 'package:alarm_clock/widgets/tasks/math_challenge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory directory;
  late int id;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    directory = await Directory.systemTemp.createTemp('alarm_lock_layout');
    await AlarmStorageService.init(databasePath: directory.path);
    id = await AlarmStorageService.insert(
      AlarmInfo.create(hour: 7, minute: 0, taskType: AlarmTaskType.math),
    );
  });

  tearDownAll(() async {
    await AlarmStorageService.close();
    await directory.delete(recursive: true);
  });

  testWidgets(
    'a stored math task hides both actions and the close swipe at 200%',
    (tester) async {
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
          home: AlarmFullScreenScreen(alarmId: id, label: '测试闹钟'),
        ),
      );
      await tester.pumpAndSettle();
      final challenge = find.byType(MathChallenge);
      expect(challenge, findsOneWidget);
      expect(find.text('关闭闹钟'), findsNothing);
      expect(find.text('稍后提醒'), findsNothing);
      expect(find.text('上划关闭'), findsNothing);
      final field = find.byType(TextField);
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      expect(field.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

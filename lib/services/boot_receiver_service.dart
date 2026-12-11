import 'alarm_scheduler_service.dart';
import 'alarm_storage_service.dart';
import 'schedule_storage_service.dart';

class BootReceiverService {
  /// Re-registers enabled alarms using the initialized worker database.
  static Future<void> rescheduleAlarmsAfterBoot() async {
    final alarms = await AlarmStorageService.getAll();
    await AlarmSchedulerService.rescheduleAll(
      alarms,
      overrides: await ScheduleStorageService.getAll(),
    );
  }
}

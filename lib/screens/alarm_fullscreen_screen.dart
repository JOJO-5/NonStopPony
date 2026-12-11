import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../widgets/dial_interface.dart';
import '../widgets/tasks/math_challenge.dart';
import '../providers/alarm_provider.dart';
import '../services/alarm_notification_service.dart';
import '../services/alarm_scheduler_service.dart';
import '../services/alarm_storage_service.dart';
import '../models/alarm_info.dart';
import '../app.dart';

/// Full-screen alarm overlay for lock-screen / screen-off state.
/// Supports swipe-up to dismiss gesture in addition to button controls.
class AlarmFullScreenScreen extends StatefulWidget {
  final int alarmId;
  final String label;

  const AlarmFullScreenScreen({
    super.key,
    required this.alarmId,
    required this.label,
  });

  static Future<void> push(
    BuildContext context, {
    required int alarmId,
    required String label,
  }) {
    return Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: true,
        pageBuilder: (_, _, _) =>
            AlarmFullScreenScreen(alarmId: alarmId, label: label),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : kMotionBase,
      ),
    );
  }

  @override
  State<AlarmFullScreenScreen> createState() => _AlarmFullScreenScreenState();
}

class _AlarmFullScreenScreenState extends State<AlarmFullScreenScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _swipeCtrl;
  late Timer _timer;
  DateTime _now = DateTime.now();
  AlarmTaskType _taskType = AlarmTaskType.none;
  bool _taskCompleted = false;
  static const _swipeThreshold = 120.0;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _swipeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    // Load alarm from DB to get taskType (needed for MathChallenge)
    _loadAlarmTaskType();
  }

  Future<void> _loadAlarmTaskType() async {
    try {
      final alarm = await AlarmStorageService.getById(widget.alarmId);
      if (alarm != null && mounted) {
        setState(() => _taskType = alarm.taskType);
      }
    } catch (e) {
      debugPrint('Failed to load alarm taskType: $e');
    }
  }

  @override
  void dispose() {
    _swipeCtrl.dispose();
    _timer.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _dismiss() async {
    await AlarmNotificationService.stopAlarmRing();
    await AlarmNotificationService().cancelAlarmNotification(widget.alarmId);

    // Reschedule repeating alarms / disable one-time alarms
    try {
      await AlarmSchedulerService.handleDismissed(widget.alarmId);
      debugPrint('Handled dismissed alarm ${widget.alarmId}');
    } catch (e) {
      debugPrint('Failed to handle dismissed alarm after dismiss: $e');
    }

    // handleDismissed() only writes the database, so refresh the in-memory list
    // here — otherwise the list screen keeps showing a stale "enabled" switch
    // until the next app launch.
    if (mounted) {
      try {
        await context.read<AlarmProvider>().loadAlarms();
      } catch (e) {
        debugPrint('Failed to refresh alarm list after dismiss: $e');
      }
    }

    if (mounted) Navigator.of(context, rootNavigator: true).pop();
  }

  Future<void> _snooze() async {
    await AlarmNotificationService.stopAlarmRing();
    await AlarmNotificationService().snoozeAlarm(
      widget.alarmId,
      '战马闹钟',
      widget.label,
    );
    if (mounted) Navigator.of(context, rootNavigator: true).pop('snooze');
  }

  @override
  Widget build(BuildContext context) {
    final timeStr =
        '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';
    final dateStr = _fmtDate(_now);

    final solving = _taskType == AlarmTaskType.math && !_taskCompleted;
    return PopScope(
      canPop: false,
      child: DialLockLayout(
        time: timeStr,
        date: dateStr,
        title: widget.label,
        swipeProgress: _swipeCtrl,
        onSwipeUpdate: solving
            ? null
            : (details) {
                if (_taskType == AlarmTaskType.math && !_taskCompleted) return;
                if (details.delta.dy < 0) {
                  _swipeCtrl.value =
                      (_swipeCtrl.value + (-details.delta.dy / _swipeThreshold))
                          .clamp(0.0, 1.0);
                }
              },
        onSwipeEnd: solving
            ? null
            : (_) {
                if (_taskType == AlarmTaskType.math && !_taskCompleted) return;
                if (_swipeCtrl.value > 0.6) {
                  _dismiss();
                } else if (MediaQuery.disableAnimationsOf(context)) {
                  _swipeCtrl.value = 0;
                } else {
                  _swipeCtrl.animateTo(
                    0,
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOut,
                  );
                }
              },
        children: [
          if (solving)
            MathChallenge(
              onSolved: () {
                setState(() => _taskCompleted = true);
                _dismiss();
              },
            )
          else ...[
            const Text(
              '闹钟响了',
              textAlign: TextAlign.center,
              style: TextStyle(color: kDialMark),
            ),
            const SizedBox(height: kSpace3),
            DialAction(
              label: '稍后提醒',
              icon: Icons.snooze_rounded,
              onPressed: _snooze,
              secondary: true,
              onDark: true,
            ),
            const SizedBox(height: kSpace3),
            DialAction(
              label: '关闭闹钟',
              icon: Icons.close_rounded,
              onPressed: _dismiss,
              onDark: true,
            ),
          ],
        ],
      ),
    );
  }

  String _fmtDate(DateTime dt) {
    const wd = [
      '\u4e00',
      '\u4e8c',
      '\u4e09',
      '\u56db',
      '\u4e94',
      '\u516d',
      '\u65e5',
    ];
    return '${dt.month}\u6708${dt.day}\u65e5 \u661f\u671f${wd[dt.weekday - 1]}';
  }
}

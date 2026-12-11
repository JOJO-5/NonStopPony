import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../widgets/dial_interface.dart';
import '../app.dart';

/// Full-screen timer overlay for lock-screen / screen-off state.
/// Supports swipe-up to dismiss gesture in addition to button control.
/// Displays the completion time and retains both dismiss gestures.
class TimerFullScreenScreen extends StatefulWidget {
  const TimerFullScreenScreen({super.key});

  static Future<bool> push(BuildContext context) {
    return Navigator.of(context, rootNavigator: true)
        .push<bool>(
          PageRouteBuilder(
            opaque: true,
            pageBuilder: (_, _, _) => const TimerFullScreenScreen(),
            transitionsBuilder: (_, animation, _, child) =>
                FadeTransition(opacity: animation, child: child),
            transitionDuration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : kMotionBase,
          ),
        )
        .then((v) => v ?? false);
  }

  @override
  State<TimerFullScreenScreen> createState() => _TimerFullScreenScreenState();
}

class _TimerFullScreenScreenState extends State<TimerFullScreenScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _swipeCtrl;
  late Timer _timer;
  DateTime _now = DateTime.now();

  static const _swipeThreshold = 120.0;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    // Swipe-up progress animation (functional, not decorative)
    _swipeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _swipeCtrl.dispose();
    _timer.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _dismiss() async {
    const channel = MethodChannel('com.example.alarm_clock/timer_background');
    try {
      await channel.invokeMethod('stopTimerRing');
    } catch (_) {}
    if (mounted) Navigator.of(context, rootNavigator: true).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final timeStr =
        '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';
    final dateStr = _fmtDate(_now);

    return DialLockLayout(
      time: timeStr,
      date: dateStr,
      title: '计时完成',
      swipeProgress: _swipeCtrl,
      onTap: _dismiss,
      onSwipeUpdate: (details) {
        if (details.delta.dy < 0) {
          _swipeCtrl.value =
              (_swipeCtrl.value + (-details.delta.dy / _swipeThreshold)).clamp(
                0.0,
                1.0,
              );
        }
      },
      onSwipeEnd: (_) {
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
        DialAction(
          label: '关闭',
          icon: Icons.close_rounded,
          onPressed: _dismiss,
          onDark: true,
        ),
      ],
    );
  }

  String _fmtDate(DateTime dt) {
    const wd = ['一', '二', '三', '四', '五', '六', '日'];
    return '${dt.month}月${dt.day}日 星期${wd[dt.weekday - 1]}';
  }
}

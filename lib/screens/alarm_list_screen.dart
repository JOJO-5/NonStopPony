import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/alarm_provider.dart';
import '../models/alarm_info.dart';
import '../services/alarm_notification_service.dart';
import '../services/holiday_service.dart';
import '../widgets/alarm_tile.dart';
import '../widgets/dial_interface.dart';
import '../providers/schedule_provider.dart';
import '../models/week_schedule.dart';
import '../app.dart';
import 'add_edit_alarm_screen.dart';
import '../utils/next_alarm_summary.dart';

class AlarmListScreen extends StatefulWidget {
  const AlarmListScreen({super.key});

  @override
  State<AlarmListScreen> createState() => _AlarmListScreenState();
}

class _AlarmListScreenState extends State<AlarmListScreen>
    with WidgetsBindingObserver {
  HolidayInfo? _todayHoliday;
  NextAlarm? _nextAlarm;
  bool _nextAlarmError = false;
  bool _nextAlarmLoading = true;
  int _nextAlarmRequest = 0;
  Timer? _nextAlarmRefreshTimer;
  AlarmProvider? _alarmProvider;
  ScheduleProvider? _scheduleProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HolidayService.changes.addListener(_onHolidayChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _alarmProvider = context.read<AlarmProvider>();
      _scheduleProvider = context.read<ScheduleProvider>();
      _alarmProvider!.addListener(_refreshNextAlarm);
      _scheduleProvider!.addListener(_refreshNextAlarm);
      _nextAlarmRefreshTimer = Timer.periodic(
        const Duration(minutes: 1),
        (_) => _refreshNextAlarm(),
      );
      _alarmProvider!.loadAlarms();
      _refreshNextAlarm();
      _loadTodayHoliday();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AlarmNotificationService().requestAndroidPermissions();
    });
  }

  @override
  void dispose() {
    HolidayService.changes.removeListener(_onHolidayChanged);
    _nextAlarmRefreshTimer?.cancel();
    _alarmProvider?.removeListener(_refreshNextAlarm);
    _scheduleProvider?.removeListener(_refreshNextAlarm);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onHolidayChanged() {
    if (!mounted) return;
    _loadTodayHoliday();
    // Recompute native alarms as well as the summary with the new calendar.
    (_alarmProvider ?? context.read<AlarmProvider>()).loadAlarms();
  }

  /// An alarm can be dismissed while the app is backgrounded (native ringing
  /// notification), which changes the database without touching the in-memory
  /// list. Reload on resume so the switches always match the stored state.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<AlarmProvider>().loadAlarms();
      _refreshNextAlarm();
      _loadTodayHoliday();
    }
  }

  Future<void> _refreshNextAlarm() async {
    final alarmProvider = _alarmProvider ?? context.read<AlarmProvider>();
    final scheduleProvider =
        _scheduleProvider ?? context.read<ScheduleProvider>();
    final request = ++_nextAlarmRequest;
    if (!alarmProvider.loaded || !scheduleProvider.loaded) return;
    if (mounted) setState(() => _nextAlarmLoading = true);
    final now = DateTime.now();
    NextAlarm? next;
    var error = false;
    try {
      final overrides = List<WeekSchedule>.from(scheduleProvider.overrides);
      next = await findNextEnabledAlarm(
        alarmProvider.alarms,
        from: now,
        triggerFor: (alarm) =>
            alarmProvider.nextTrigger(alarm, overrides: overrides),
      );
    } catch (e) {
      debugPrint('Failed to refresh next alarm summary: $e');
      error = true;
    }
    if (!mounted || request != _nextAlarmRequest) return;
    setState(() {
      _nextAlarm = next;
      _nextAlarmError = error;
      _nextAlarmLoading = false;
    });
  }

  Future<void> _loadTodayHoliday() async {
    final info = await HolidayService.getHolidayInfo(DateTime.now());
    if (mounted) {
      setState(() {
        _todayHoliday = info;
      });
    }
  }

  Future<void> _navigateToAdd() async {
    final result = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const AddEditAlarmScreen()));
    if (result == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('闹钟已保存')));
      await context.read<AlarmProvider>().loadAlarms();
    }
  }

  Future<void> _navigateToEdit(AlarmInfo alarm) async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AddEditAlarmScreen(alarm: alarm)),
    );
    if (result == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('闹钟已保存')));
      await context.read<AlarmProvider>().loadAlarms();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final now = DateTime.now();
    const weekDays = [
      '\u4e00',
      '\u4e8c',
      '\u4e09',
      '\u56db',
      '\u4e94',
      '\u516d',
      '\u65e5',
    ];
    final dateStr =
        '${now.month}\u6708${now.day}\u65e5 \u661f\u671f${weekDays[now.weekday - 1]}';
    final isSingleWeek =
        context.watch<ScheduleProvider>().resolveWeekTypeByDate(now) ==
        WeekType.single;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Consumer<AlarmProvider>(
          builder: (context, provider, _) {
            final active = provider.alarms
                .where((alarm) => alarm.isEnabled)
                .toList();
            final inactive = provider.alarms
                .where((alarm) => !alarm.isEnabled)
                .toList();
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    kSpace5,
                    kSpace3,
                    kSpace5,
                    kSpace5,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _AlarmHeader(date: dateStr, onAdd: _navigateToAdd),
                        const SizedBox(height: kSpace4),
                        _NextAlarmSummary(
                          alarm: _nextAlarm,
                          loading: _nextAlarmLoading,
                          error: _nextAlarmError,
                          empty: provider.loaded && provider.alarms.isEmpty,
                          now: now,
                        ),
                        const SizedBox(height: kSpace3),
                        Wrap(
                          spacing: kSpace3,
                          runSpacing: kSpace1,
                          children: [
                            _DayDetail(
                              icon: isSingleWeek
                                  ? Icons.wb_twilight_rounded
                                  : Icons.weekend_rounded,
                              text: isSingleWeek ? '本周单休' : '本周双休',
                            ),
                            if (_todayHoliday != null)
                              _DayDetail(
                                icon: _todayHoliday!.isHoliday
                                    ? Icons.beach_access_rounded
                                    : Icons.work_rounded,
                                text:
                                    _todayHoliday!.name ??
                                    (_todayHoliday!.isHoliday ? '假期' : '补班'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (provider.loaded && provider.alarms.isNotEmpty) ...[
                  if (active.isNotEmpty)
                    const SliverToBoxAdapter(child: _AlarmSectionLabel('已启用')),
                  SliverList.builder(
                    itemCount:
                        active.length +
                        inactive.length +
                        (inactive.isNotEmpty ? 1 : 0),
                    itemBuilder: (context, index) {
                      // Section header before inactive group
                      if (inactive.isNotEmpty && index == active.length) {
                        return const _AlarmSectionLabel('已停用');
                      }

                      final alarm = index < active.length
                          ? active[index]
                          : inactive[index - active.length - 1];

                      return Dismissible(
                        key: ValueKey(alarm.id),
                        direction: DismissDirection.endToStart,
                        confirmDismiss: (_) async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              scrollable: true,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(kRadiusLg),
                              ),
                              title: const Text('\u5220\u9664\u95f9\u949f'),
                              content: Text(
                                '\u786e\u5b9a\u8981\u5220\u9664 ${alarm.hour}:${alarm.minute.toString().padLeft(2, '0')} \u7684\u95f9\u949f\u5417\uff1f',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(false),
                                  child: const Text(
                                    '\u53d6\u6d88',
                                    style: TextStyle(
                                      color: kBrandTextSecondary,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(true),
                                  child: const Text(
                                    '\u5220\u9664',
                                    style: TextStyle(color: kSemanticError),
                                  ),
                                ),
                              ],
                            ),
                          );
                          return confirm ?? false;
                        },
                        onDismissed: (_) {
                          context.read<AlarmProvider>().removeAlarm(alarm.id!);
                        },
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: kSpace6),
                          margin: const EdgeInsets.symmetric(
                            horizontal: kSpace5,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: kSemanticError,
                            borderRadius: BorderRadius.circular(kRadiusLg),
                          ),
                          child: const Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                        child: AlarmTile(
                          alarm: alarm,
                          onToggle: () => context
                              .read<AlarmProvider>()
                              .toggleAlarm(alarm.id!),
                          onTap: () => _navigateToEdit(alarm),
                        ),
                      );
                    },
                  ),
                ],
                SliverToBoxAdapter(
                  child: SizedBox(height: bottomInset + kSpace3),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AlarmHeader extends StatelessWidget {
  const _AlarmHeader({required this.date, required this.onAdd});

  final String date;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final heading = DialHeading('战马闹钟', detail: date);
    final add = DialAction(label: '添加闹钟', icon: Icons.add, onPressed: onAdd);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 300 ||
            MediaQuery.textScalerOf(context).scale(14) > 21) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              const SizedBox(height: kSpace2),
              add,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: heading),
            const SizedBox(width: kSpace3),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth / 2),
              child: add,
            ),
          ],
        );
      },
    );
  }
}

class _AlarmSectionLabel extends StatelessWidget {
  const _AlarmSectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(kSpace5, kSpace1, kSpace5, kSpace1),
    child: Semantics(
      header: true,
      child: Text(
        label,
        style: const TextStyle(
          color: kBrandTextSecondary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class _NextAlarmSummary extends StatelessWidget {
  final NextAlarm? alarm;
  final bool loading;
  final bool error;
  final bool empty;
  final DateTime now;

  const _NextAlarmSummary({
    required this.alarm,
    required this.loading,
    required this.error,
    required this.empty,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: highContrast ? kBrandSurface : null,
        gradient: highContrast
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFAFFFFFF),
                  Color(0xC2CCF5EB),
                  Color(0x9FB2D9FB),
                ],
                stops: [0, .56, 1],
              ),
        boxShadow: highContrast ? null : kShadowSoft,
        borderRadius: BorderRadius.circular(kRadiusLg),
        border: Border.all(
          color: highContrast ? kBrandTextSecondary : Colors.white,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(kSpace4),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final trigger = alarm?.trigger;
            // Reserve space for the longest date and countdown before
            // showing the decorative dial. Text always takes priority.
            if (trigger == null ||
                empty ||
                loading ||
                error ||
                highContrast ||
                constraints.maxWidth <
                    108 + MediaQuery.textScalerOf(context).scale(180) ||
                MediaQuery.textScalerOf(context).scale(14) > 17) {
              return _content();
            }
            return Row(
              children: [
                Expanded(child: _content()),
                const SizedBox(width: kSpace2),
                CustomPaint(
                  size: const Size.square(100),
                  painter: _AlarmDialPainter(trigger),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _content() {
    final heading = Semantics(
      header: true,
      child: const Text(
        '下一次响铃',
        style: TextStyle(
          color: kBrandCopperDeep,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    final status = switch ((empty, loading, error, alarm)) {
      (true, _, _, _) => '还没有闹钟',
      (_, true, _, _) => '正在查找下一次响铃',
      (_, _, true, _) => '暂时无法获取下次响铃时间',
      (_, _, _, null) => '暂无待响铃闹钟',
      _ => null,
    };
    if (status != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading,
          const SizedBox(height: kSpace1),
          Text(
            status,
            style: const TextStyle(
              color: kBrandTextPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    }
    final trigger = alarm!.trigger;
    final time =
        '${trigger.hour.toString().padLeft(2, '0')}:${trigger.minute.toString().padLeft(2, '0')}';
    final day = DateTime(trigger.year, trigger.month, trigger.day);
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final dayLabel = day == today
        ? '今天'
        : (day == tomorrow
              ? '明天'
              : '${trigger.month}\u6708${trigger.day}\u65e5');
    final remaining = trigger.difference(now);
    final safeMinutes = remaining.inMinutes.clamp(0, 1000000);
    final hours = safeMinutes ~/ 60;
    final minutes = safeMinutes % 60;
    final countdown = safeMinutes < 1
        ? '即将响铃'
        : (hours > 0 ? '还有$hours小时$minutes分' : '还有$minutes分钟');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: kSpace2,
            children: [
              heading,
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: kSpace2,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xA6FFFFFF),
                  borderRadius: BorderRadius.circular(kRadiusPill),
                ),
                child: Text(
                  dayLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: kBrandCopperDeep,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: kSpace1),
        Text(
          time,
          style: const TextStyle(
            color: kBrandTextPrimary,
            fontSize: 52,
            letterSpacing: -1.4,
            fontWeight: FontWeight.w600,
            fontFeatures: [FontFeature.tabularFigures()],
            height: 1.1,
          ),
        ),
        const SizedBox(height: kSpace1),
        Text(
          countdown,
          style: const TextStyle(
            fontSize: 14,
            color: kBrandTextSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// A static glass dial showing the scheduled trigger, never the current time.
class _AlarmDialPainter extends CustomPainter {
  const _AlarmDialPainter(this.trigger);

  final DateTime trigger;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final bounds = Offset.zero & size;
    final paint = Paint();
    canvas.drawCircle(
      center,
      49,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0x6091C6D5), Color(0xEEFFFFFF)],
        ).createShader(bounds),
    );
    canvas.drawCircle(
      center,
      46,
      paint
        ..shader = const RadialGradient(
          center: Alignment(.35, .5),
          radius: .85,
          colors: [Color(0xFFEEFFFB), Color(0xFFB1E5E7), Color(0xFF87BDCF)],
        ).createShader(bounds),
    );

    canvas.drawArc(
      bounds.deflate(2),
      math.pi * 1.06,
      math.pi * .57,
      false,
      paint
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..color = Colors.white,
    );

    canvas.save();
    canvas.translate(center.dx, center.dy);
    paint.style = PaintingStyle.fill;
    for (var i = 0; i < 60; i++) {
      final major = i % 5 == 0;
      paint
        ..color = major ? kBrandCopper : const Color(0x66528C9C)
        ..strokeWidth = major ? 1.8 : .9;
      canvas.drawLine(
        Offset(0, major ? -35 : -39),
        const Offset(0, -41),
        paint,
      );
      canvas.rotate(math.pi / 30);
    }

    void hand(double turns, double length, double width, Color color) {
      canvas.save();
      canvas.rotate(turns * 2 * math.pi);
      canvas.drawLine(
        Offset.zero,
        Offset(0, -length),
        paint
          ..strokeWidth = width
          ..color = color,
      );
      canvas.restore();
    }

    hand(
      (trigger.hour % 12 + trigger.minute / 60) / 12,
      22,
      4,
      kBrandTextPrimary,
    );
    hand(trigger.minute / 60, 32, 2.5, kBrandCopperDeep);
    canvas.drawCircle(Offset.zero, 4, paint..color = kBrandCopperDeep);
    canvas.drawCircle(Offset.zero, 1.7, paint..color = Colors.white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AlarmDialPainter oldDelegate) =>
      trigger != oldDelegate.trigger;
}

class _DayDetail extends StatelessWidget {
  const _DayDetail({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: kBrandTextSecondary),
      const SizedBox(width: kSpace1),
      Flexible(
        child: Text(
          text,
          style: const TextStyle(
            color: kBrandTextSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ],
  );
}

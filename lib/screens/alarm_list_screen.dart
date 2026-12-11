import 'dart:async';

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
    final colorScheme = Theme.of(context).colorScheme;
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
      backgroundColor: kBrandWarmBg,
      body: SafeArea(
        child: Consumer<AlarmProvider>(
          builder: (context, provider, _) {
            final active = provider.alarms
                .where((alarm) => alarm.isEnabled)
                .toList();
            final inactive = provider.alarms
                .where((alarm) => !alarm.isEnabled)
                .toList();
            return Column(
              children: [
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          kSpace5,
                          kSpace3,
                          kSpace5,
                          kSpace4,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DialHeading('战马闹钟', detail: dateStr),
                              const SizedBox(height: kSpace3),
                              DialPlate(
                                child: _NextAlarmSummary(
                                  alarm: _nextAlarm,
                                  loading: _nextAlarmLoading,
                                  error: _nextAlarmError,
                                  now: now,
                                ),
                              ),
                              const SizedBox(height: kSpace3),
                              Wrap(
                                spacing: kSpace2,
                                runSpacing: kSpace2,
                                children: [
                                  _HeroPill(
                                    icon: isSingleWeek
                                        ? Icons.wb_twilight_rounded
                                        : Icons.weekend_rounded,
                                    text: isSingleWeek ? '本周单休' : '本周双休',
                                    color: isSingleWeek
                                        ? kBrandCopperDeep
                                        : kSemanticSuccess,
                                  ),
                                  if (_todayHoliday != null)
                                    _HeroPill(
                                      icon: _todayHoliday!.isHoliday
                                          ? Icons.beach_access_rounded
                                          : Icons.work_rounded,
                                      text:
                                          _todayHoliday!.name ??
                                          (_todayHoliday!.isHoliday
                                              ? '假期'
                                              : '补班'),
                                      color: _todayHoliday!.isHoliday
                                          ? kSemanticSuccess
                                          : kBrandCopperDeep,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!provider.loaded)
                        const SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: CircularProgressIndicator(
                              color: kBrandCopper,
                            ),
                          ),
                        )
                      else if (provider.alarms.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: _EmptyHero(onAdd: _navigateToAdd),
                        )
                      else ...[
                        if (active.isNotEmpty)
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                kSpace6,
                                kSpace2,
                                kSpace6,
                                kSpace1,
                              ),
                              child: DialHeading('已启用'),
                            ),
                          ),
                        SliverList.builder(
                          itemCount:
                              active.length +
                              inactive.length +
                              (inactive.isNotEmpty ? 1 : 0),
                          itemBuilder: (context, index) {
                            // Section header before inactive group
                            if (inactive.isNotEmpty && index == active.length) {
                              return Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  kSpace6,
                                  kSpace4,
                                  kSpace6,
                                  kSpace2,
                                ),
                                child: Text(
                                  '\u5df2\u505c\u7528',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: colorScheme.onSurfaceVariant,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              );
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
                                      borderRadius: BorderRadius.circular(
                                        kRadiusLg,
                                      ),
                                    ),
                                    title: const Text(
                                      '\u5220\u9664\u95f9\u949f',
                                    ),
                                    content: Text(
                                      '\u786e\u5b9a\u8981\u5220\u9664 ${alarm.hour}:${alarm.minute.toString().padLeft(2, '0')} \u7684\u95f9\u949f\u5417\uff1f',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(false),
                                        child: const Text(
                                          '\u53d6\u6d88',
                                          style: TextStyle(
                                            color: kBrandTextSecondary,
                                          ),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(true),
                                        child: const Text(
                                          '\u5220\u9664',
                                          style: TextStyle(
                                            color: kSemanticError,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                                return confirm ?? false;
                              },
                              onDismissed: (_) {
                                context.read<AlarmProvider>().removeAlarm(
                                  alarm.id!,
                                );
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
                                  borderRadius: BorderRadius.circular(
                                    kRadiusLg,
                                  ),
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
                        const SliverToBoxAdapter(
                          child: SizedBox(height: kSpace3),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!provider.loaded || provider.alarms.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      kSpace5,
                      0,
                      kSpace5,
                      kSpace3,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: DialAction(
                        label: '添加闹钟',
                        icon: Icons.add,
                        onPressed: _navigateToAdd,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NextAlarmSummary extends StatelessWidget {
  final NextAlarm? alarm;
  final bool loading;
  final bool error;
  final DateTime now;

  const _NextAlarmSummary({
    required this.alarm,
    required this.loading,
    required this.error,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Row(
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: kDialLight),
          ),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              '正在查找下一次响铃',
              style: TextStyle(fontSize: 13, color: kDialLight),
            ),
          ),
        ],
      );
    }
    if (error) {
      return const Text(
        '暂时无法获取下次响铃时间',
        style: TextStyle(
          fontSize: 14,
          color: kDialLight,
          fontWeight: FontWeight.w600,
        ),
      );
    }
    if (alarm == null) {
      return const Text(
        '暂无待响铃闹钟',
        style: TextStyle(
          fontSize: 14,
          color: kDialLight,
          fontWeight: FontWeight.w600,
        ),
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
        const Text(
          '下一次响铃',
          style: TextStyle(
            fontSize: 12,
            color: kDialMark,
            fontWeight: FontWeight.w600,
          ),
        ),
        DialReadout(time, size: 54),
        Text(
          '$dayLabel · $countdown',
          style: const TextStyle(
            fontSize: 13,
            color: kDialLight,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _HeroPill extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _HeroPill({
    required this.icon,
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: kSpace3, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(kRadiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyHero extends StatelessWidget {
  const _EmptyHero({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kSpace6, kSpace3, kSpace6, kSpace6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.alarm_add_rounded,
              size: 42,
              color: kBrandCopperDeep,
            ),
            const SizedBox(height: kSpace2),
            const DialHeading('还没有闹钟'),
            const SizedBox(height: kSpace3),
            DialAction(label: '添加闹钟', icon: Icons.add, onPressed: onAdd),
          ],
        ),
      ),
    );
  }
}

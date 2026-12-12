import 'package:flutter/material.dart';

import '../models/week_schedule.dart';
import '../providers/schedule_provider.dart';
import '../services/holiday_service.dart';
import '../utils/date_utils.dart' as alarm_utils;
import '../app.dart';
import 'content_surface.dart';

/// Monthly calendar widget showing week rows with 单休/双休 type badges
/// and holiday/workday markers.
///
/// Features:
/// - Holiday days shown with green background
/// - Make-up workdays (补班) shown with orange background
/// - Chain-linkage: toggling one week automatically updates subsequent weeks
/// - Override indicator for manually-set weeks
class WeekScheduleCalendar extends StatefulWidget {
  final int year;
  final int month;
  final ScheduleProvider provider;

  const WeekScheduleCalendar({
    super.key,
    required this.year,
    required this.month,
    required this.provider,
  });

  @override
  State<WeekScheduleCalendar> createState() => _WeekScheduleCalendarState();
}

class _WeekScheduleCalendarState extends State<WeekScheduleCalendar> {
  static const _orange = kBrandCopper;
  static const _green = kSemanticSuccess;

  /// Cached holiday info for the current month
  Map<String, HolidayInfo> _holidayMap = {};
  int _holidayRequest = 0;

  @override
  void initState() {
    super.initState();
    HolidayService.changes.addListener(_loadHolidays);
    _loadHolidays();
  }

  @override
  void dispose() {
    HolidayService.changes.removeListener(_loadHolidays);
    super.dispose();
  }

  @override
  void didUpdateWidget(WeekScheduleCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.year != widget.year || oldWidget.month != widget.month) {
      _loadHolidays();
    }
  }

  Future<void> _loadHolidays() async {
    final request = ++_holidayRequest;
    try {
      final holidays = await HolidayService.getMonthHolidays(
        widget.year,
        widget.month,
      );
      if (mounted && request == _holidayRequest) {
        setState(() {
          _holidayMap = {
            for (final h in holidays)
              h.date.toIso8601String().substring(0, 10): h,
          };
        });
      }
    } catch (e) {
      debugPrint('Failed to load holidays: $e');
    }
  }

  HolidayInfo? _getHolidayInfo(DateTime day) {
    final key = day.toIso8601String().substring(0, 10);
    return _holidayMap[key];
  }

  @override
  Widget build(BuildContext context) {
    final weeks = _buildMonthWeeks(widget.year, widget.month);

    return Column(
      children: [
        _buildDayHeader(),
        const SizedBox(height: 8),
        ...weeks.map((week) => _buildWeekRow(context, week)),
      ],
    );
  }

  /// Builds the Mon–Sun header row.
  Widget _buildDayHeader() {
    const labels = ['一', '二', '三', '四', '五', '六', '日'];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          ...labels.map((label) {
            final isWeekend = label == '六' || label == '日';
            return Expanded(
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isWeekend ? _orange : kBrandTextSecondary,
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  /// Builds a single week row with label, badge, and day cells.
  Widget _buildWeekRow(BuildContext context, _WeekData week) {
    // Use the row actual Monday to compute the week type. The previous
    // implementation used (year, month, weekOfMonth), which can disagree
    // with the displayed row when a month starts mid-week: the grid first
    // row often contains days from the previous month, so the
    // (year, month, 1) anchor would refer to a different weekNumber than
    // the Monday shown in the row. Anchor on week.days.first (the Monday)
    // so the badge always matches the Saturday rendered on screen.
    final rowMonday = week.days.first;
    final weekType = widget.provider.resolveWeekTypeByDate(rowMonday);
    final hasOverride = widget.provider.hasOverrideForWeek(
      widget.year,
      widget.month,
      week.weekOfMonth,
    );
    final isSingle = weekType == WeekType.single;
    final badgeColor = isSingle ? _orange : _green;
    final badgeText = isSingle ? '单休' : '双休';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: DecoratedBox(
        decoration: contentSurfaceDecoration(
          context,
          radius: kRadiusMd,
          borderWidth: 1,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(kRadiusMd),
            onTap: () => _showWeekTypeSheet(
              context,
              week.weekOfMonth,
              weekType,
              week.days.first,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: kSpace2,
                          runSpacing: kSpace1,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '第${week.weekOfMonth}周',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              badgeText,
                              style: TextStyle(
                                color: badgeColor,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (hasOverride) const Text('(手动)'),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: kBrandCopperDeep,
                      ),
                    ],
                  ),
                  const Divider(height: kSpace4, color: kBrandOutlineVariant),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final day in week.days)
                        Expanded(child: _buildDayCell(day, isSingle)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Builds a single day cell with holiday/workday markers.
  Widget _buildDayCell(DateTime day, bool isSingleWeek) {
    final isCurrentMonth = day.month == widget.month;
    final isSaturday = day.weekday == DateTime.saturday;
    final isSunday = day.weekday == DateTime.sunday;
    final isWeekend = isSaturday || isSunday;
    final isToday = _isToday(day);
    final holiday = _getHolidayInfo(day);

    // Determine the cell state
    final isHoliday = holiday?.isHoliday ?? false;
    final isWorkday = holiday?.isWorkday ?? false;

    // Determine if weekend day should be dimmed (off)
    final isOff =
        isWeekend &&
        ((isSunday && !isWorkday) ||
            (isSaturday && !isSingleWeek && !isWorkday));

    // Background color logic
    Color? bgColor;
    Color textColor;
    String? marker; // Small text like "休" or "班"

    if (!isCurrentMonth) {
      textColor = kBrandTextMuted;
      marker = null;
    } else if (isHoliday) {
      // Statutory holiday — green background
      bgColor = _green.withValues(alpha: 0.12);
      textColor = _green;
      marker = '休';
    } else if (isWorkday) {
      // Make-up workday (补班) — orange background
      bgColor = _orange.withValues(alpha: 0.12);
      textColor = _orange;
      marker = '班';
    } else if (isOff) {
      textColor = kBrandTextSecondary;
      marker = null;
    } else if (isWeekend && isCurrentMonth) {
      textColor = _orange;
      marker = null;
    } else {
      textColor = kBrandTextPrimary;
      marker = null;
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 28),
            decoration: isToday
                ? BoxDecoration(
                    color: _orange,
                    borderRadius: BorderRadius.circular(kRadiusSm),
                  )
                : (bgColor != null
                      ? BoxDecoration(
                          color: bgColor,
                          borderRadius: BorderRadius.circular(6),
                        )
                      : null),
            child: Center(
              child: Text(
                '${day.day}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                  color: isToday ? Colors.white : textColor,
                ),
              ),
            ),
          ),
          // Show marker (休/班) below the day number
          if (marker != null && isCurrentMonth)
            Text(
              marker,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: textColor,
                height: 1.2,
              ),
            )
          else
            const SizedBox(height: 10),
        ],
      ),
    );
  }

  /// Shows a bottom sheet to toggle the week type.
  void _showWeekTypeSheet(
    BuildContext context,
    int weekOfMonth,
    WeekType currentType,
    DateTime rowMonday,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        const rim = BorderRadius.vertical(top: Radius.circular(kRadiusXl));
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF6FCFF), Color(0xFFE0F3F0)],
            ),
            borderRadius: rim,
            border: Border.all(color: const Color(0xFFB4D4DE)),
          ),
          child: SafeArea(
            top: false,
            child: _WeekTypeSheet(
              year: widget.year,
              month: widget.month,
              weekOfMonth: weekOfMonth,
              rowMonday: rowMonday,
              currentType: currentType,
              provider: widget.provider,
            ),
          ),
        );
      },
    );
  }

  bool _isToday(DateTime day) {
    final now = DateTime.now();
    return day.year == now.year && day.month == now.month && day.day == now.day;
  }

  /// Builds the list of weeks for the given month.
  List<_WeekData> _buildMonthWeeks(int year, int month) {
    final firstDay = DateTime(year, month, 1);
    final startWeekday = firstDay.weekday;
    final mondayOffset = startWeekday - DateTime.monday;
    final gridStart = firstDay.subtract(Duration(days: mondayOffset));

    final weeks = <_WeekData>[];
    var weekStart = gridStart;
    var weekIndex = 1;

    while (true) {
      final days = List.generate(7, (i) => weekStart.add(Duration(days: i)));
      final hasMonthDay = days.any((d) => d.month == month && d.year == year);
      if (!hasMonthDay && weekIndex > 1) break;
      if (weekIndex > 6) break;

      weeks.add(_WeekData(weekOfMonth: weekIndex, days: days));
      weekStart = weekStart.add(const Duration(days: 7));
      weekIndex++;
    }

    return weeks;
  }
}

class _WeekData {
  final int weekOfMonth;
  final List<DateTime> days;

  _WeekData({required this.weekOfMonth, required this.days});
}

/// Bottom sheet for toggling week type between auto/单休/双休.
class _WeekTypeSheet extends StatelessWidget {
  final int year;
  final int month;
  final int weekOfMonth;
  final DateTime rowMonday;
  final WeekType currentType;
  final ScheduleProvider provider;

  const _WeekTypeSheet({
    required this.year,
    required this.month,
    required this.weekOfMonth,
    required this.rowMonday,
    required this.currentType,
    required this.provider,
  });

  static const _orange = kBrandCopper;
  static const _green = kSemanticSuccess;

  @override
  Widget build(BuildContext context) {
    final autoType = alarm_utils.autoWeekType(rowMonday);
    final hasOverride = provider.hasOverrideForWeek(year, month, weekOfMonth);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: kBrandOutlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Text(
            '第$weekOfMonth周 日程设置',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: kBrandTextPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '自动类型：${alarm_utils.weekTypeLabel(autoType)}',
            style: const TextStyle(fontSize: 13, color: kBrandTextSecondary),
          ),
          const SizedBox(height: 4),
          const Text(
            '切换后，后续周将自动联动调整',
            style: TextStyle(fontSize: 12, color: kBrandCopperDeep),
          ),
          const SizedBox(height: 20),
          _buildOption(
            context: context,
            label: '单休',
            subtitle: '周六上班，周日休息',
            color: _orange,
            isSelected: currentType == WeekType.single,
            onTap: () => _selectType(context, WeekType.single),
          ),
          const SizedBox(height: 12),
          _buildOption(
            context: context,
            label: '双休',
            subtitle: '周六周日都休息',
            color: _green,
            isSelected: currentType == WeekType.double,
            onTap: () => _selectType(context, WeekType.double),
          ),
          if (hasOverride) ...[
            const SizedBox(height: 12),
            _buildResetOption(context),
          ],
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildOption({
    required BuildContext context,
    required String label,
    required String subtitle,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.1) : kBrandSurfaceAlt,
          borderRadius: BorderRadius.circular(12),
          border: isSelected ? Border.all(color: color, width: 1.5) : null,
        ),
        child: Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? color : Colors.transparent,
                border: Border.all(
                  color: isSelected ? color : kBrandOutline,
                  width: 1.5,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? color : kBrandTextPrimary,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: kBrandTextSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResetOption(BuildContext context) {
    return GestureDetector(
      onTap: () => _resetToAuto(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: kBrandSurfaceAlt,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(
          children: [
            Icon(Icons.restore, size: 18, color: kBrandTextSecondary),
            SizedBox(width: 12),
            Text(
              '恢复自动（后续周也会联动重算）',
              style: TextStyle(
                fontSize: 14,
                color: kBrandTextSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _selectType(BuildContext context, WeekType type) async {
    await provider.setOverride(
      year,
      month,
      weekOfMonth,
      type,
      weekIndex: alarm_utils.weekNumber(rowMonday),
    );
    if (context.mounted) Navigator.of(context).pop();
  }

  Future<void> _resetToAuto(BuildContext context) async {
    await provider.removeOverride(year, month, weekOfMonth);
    if (context.mounted) Navigator.of(context).pop();
  }
}

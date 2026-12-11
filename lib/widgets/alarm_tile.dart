import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/alarm_info.dart';
import '../models/week_schedule.dart';
import '../providers/schedule_provider.dart';
import '../app.dart';

/// A tile displaying a single alarm with large time, repeat info, and toggle.
class AlarmTile extends StatelessWidget {
  final AlarmInfo alarm;
  final VoidCallback onToggle;
  final VoidCallback onTap;

  const AlarmTile({
    super.key,
    required this.alarm,
    required this.onToggle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = alarm.isEnabled;

    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: kSpace5,
        vertical: kSpace1,
      ),
      decoration: BoxDecoration(
        color: kBrandSurface,
        borderRadius: BorderRadius.circular(kRadiusMd),
        border: Border.all(
          color: MediaQuery.highContrastOf(context)
              ? kBrandTextSecondary
              : kBrandOutlineVariant,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(kRadiusMd),
        child: Semantics(
          onTapHint: '编辑闹钟',
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(kRadiusMd),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                kSpace4,
                kSpace3,
                kSpace3,
                kSpace3,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _TimeDisplay(alarm: alarm),
                        const SizedBox(height: kSpace1),
                        _MetaRow(alarm: alarm),
                      ],
                    ),
                  ),
                  const SizedBox(width: kSpace2),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: kBrandTextMuted,
                  ),
                  const SizedBox(width: kSpace2),
                  Semantics(
                    label: '闹钟启用状态',
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Switch(value: isActive, onChanged: (_) => onToggle()),
                        Text(
                          isActive ? '已开启' : '已停用',
                          style: const TextStyle(
                            fontSize: 12,
                            color: kBrandTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Large time display: "7:30"
class _TimeDisplay extends StatelessWidget {
  final AlarmInfo alarm;
  const _TimeDisplay({required this.alarm});

  @override
  Widget build(BuildContext context) {
    final h = alarm.hour.toString().padLeft(2, '0');
    final m = alarm.minute.toString().padLeft(2, '0');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$h:$m',
          style: TextStyle(
            color: alarm.isEnabled ? kBrandTextPrimary : kBrandTextMuted,
            fontSize: 32,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
            height: 1.15,
          ),
        ),
        if (alarm.label != null && alarm.label!.isNotEmpty)
          Text(
            alarm.label!,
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

/// Repeat description + week type badge row
class _MetaRow extends StatelessWidget {
  final AlarmInfo alarm;
  const _MetaRow({required this.alarm});

  @override
  Widget build(BuildContext context) {
    final badges = <Widget>[];

    final repeatText = _repeatLabel(alarm);
    if (repeatText != null) {
      badges.add(
        _Badge(
          text: repeatText,
          outlined: true,
          color: alarm.isEnabled ? null : kBrandTextMuted,
        ),
      );
    }

    final weekBadge = _weekBadge(context, alarm);
    if (weekBadge != null) {
      badges.add(weekBadge);
    }

    if (badges.isEmpty) return const SizedBox.shrink();

    return Wrap(spacing: 6, runSpacing: 4, children: badges);
  }

  String? _repeatLabel(AlarmInfo a) {
    switch (a.repeatType) {
      case RepeatType.once:
        return '\u4ec5\u4e00\u6b21';
      case RepeatType.daily:
        return '\u6bcf\u5929';
      case RepeatType.weekdays:
        return '\u5de5\u4f5c\u65e5';
      case RepeatType.weekends:
        return '\u5468\u672b';
      case RepeatType.singleRest:
        return '\u5355\u4f11';
      case RepeatType.doubleRest:
        return '\u53cc\u4f11';
      case RepeatType.custom:
        if (a.weekdays.isEmpty) return '\u4ec5\u4e00\u6b21';
        final sorted = List<int>.from(a.weekdays)..sort();
        return sorted
            .map((d) {
              const m = {
                1: '\u4e00',
                2: '\u4e8c',
                3: '\u4e09',
                4: '\u56db',
                5: '\u4e94',
                6: '\u516d',
                7: '\u65e5',
              };
              return m[d] ?? '';
            })
            .join(' ');
    }
  }

  Widget? _weekBadge(BuildContext context, AlarmInfo a) {
    if (a.repeatType != RepeatType.singleRest &&
        a.repeatType != RepeatType.doubleRest) {
      return null;
    }
    final now = DateTime.now();
    // Use ScheduleProvider's resolveWeekTypeByDate which includes overrides,
    // NOT the top-level resolveWeekType() with empty overrides list.
    final provider = context.watch<ScheduleProvider>();
    final wt = provider.resolveWeekTypeByDate(now);
    final isSingle = wt == WeekType.single;

    if (a.repeatType == RepeatType.singleRest) {
      return _Badge(
        text: isSingle
            ? '\u672c\u5468\u5355\u4f11'
            : '\u672c\u5468\u53cc\u4f11',
        color: isSingle ? kBrandCopper : kSemanticSuccess,
      );
    }
    return const _Badge(text: '\u5468\u672b\u5173\u95ed', outlined: true);
  }
}

/// A small tag badge
class _Badge extends StatelessWidget {
  final String text;
  final Color? color;
  final bool outlined;

  const _Badge({required this.text, this.color, this.outlined = false});

  @override
  Widget build(BuildContext context) {
    final c = color ?? kBrandTextSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: outlined ? null : c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: outlined
            ? Border.all(color: c.withValues(alpha: 0.35), width: 0.5)
            : null,
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: c),
      ),
    );
  }
}

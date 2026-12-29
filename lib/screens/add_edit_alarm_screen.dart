import '../widgets/home_glass_background.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/alarm_info.dart';
import '../providers/alarm_provider.dart';
import '../widgets/repeat_picker.dart';
import '../widgets/content_surface.dart';
import '../widgets/dial_interface.dart';
import '../widgets/glass_controls.dart';
import '../screens/ringtone_picker_screen.dart';
import '../app.dart';

class AddEditAlarmScreen extends StatefulWidget {
  final AlarmInfo? alarm;
  const AddEditAlarmScreen({super.key, this.alarm});

  @override
  State<AddEditAlarmScreen> createState() => _AddEditAlarmScreenState();
}

class _AddEditAlarmScreenState extends State<AddEditAlarmScreen> {
  late int _hour, _minute;
  late int _saturdayHour, _saturdayMinute;
  late List<int> _selectedDays;
  late RepeatType _repeatType;
  late TextEditingController _labelController;
  late String _ringtone; // URI
  late String _ringtoneTitle; // Display name
  late AlarmTaskType _taskType;
  bool _saving = false;

  /// Fixed extent controllers for the hour and minute pickers.
  late FixedExtentScrollController _hourController;
  late FixedExtentScrollController _minuteController;
  late FixedExtentScrollController _satHourController;
  late FixedExtentScrollController _satMinuteController;

  bool get _isEditing => widget.alarm != null;

  @override
  void initState() {
    super.initState();
    final a = widget.alarm;
    _hour = a?.hour ?? 7;
    _minute = a?.minute ?? 0;
    _saturdayHour = a?.saturdayHour ?? 8;
    _saturdayMinute = a?.saturdayMinute ?? 0;
    _selectedDays = a != null ? List<int>.from(a.weekdays) : [];
    _repeatType = a?.repeatType ?? RepeatType.once;
    _labelController = TextEditingController(text: a?.label ?? '');
    _ringtone = a?.ringtone ?? 'default';
    _ringtoneTitle = a?.ringtoneTitle ?? '默认';
    _taskType = a?.taskType ?? AlarmTaskType.none;

    // Initialise scroll controllers so the wheels start at the correct value.
    _hourController = FixedExtentScrollController(initialItem: _hour);
    _minuteController = FixedExtentScrollController(initialItem: _minute);
    _satHourController = FixedExtentScrollController(
      initialItem: _saturdayHour,
    );
    _satMinuteController = FixedExtentScrollController(
      initialItem: _saturdayMinute,
    );
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    _satHourController.dispose();
    _satMinuteController.dispose();
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final alarm = AlarmInfo.create(
        id: widget.alarm?.id,
        hour: _hour,
        minute: _minute,
        repeatType: _repeatType,
        weekdays: _selectedDays,
        label: _labelController.text.isEmpty ? null : _labelController.text,
        ringtone: _ringtone,
        ringtoneTitle: _ringtoneTitle,
        saturdayHour: _saturdayHour,
        saturdayMinute: _saturdayMinute,
        taskType: _taskType,
      );
      final provider = context.read<AlarmProvider>();
      if (_isEditing) {
        await provider.updateAlarm(alarm);
      } else {
        await provider.addAlarm(alarm);
      }
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Opens the full-screen ringtone picker page
  Future<void> _showRingtonePicker() async {
    final result = await Navigator.push<RingtoneSelection>(
      context,
      PageRouteBuilder(
        opaque: true,
        pageBuilder: (_, _, _) => RingtonePickerScreen(
          currentRingtone: _ringtone,
          currentRingtoneTitle: _ringtoneTitle,
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 250),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _ringtone = result.uri;
        _ringtoneTitle = result.title;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final timeStr =
        '${_hour.toString().padLeft(2, '0')}:${_minute.toString().padLeft(2, '0')}';

    return WaterScaffold(
      appBar: AppBar(
        title: Text(
          _isEditing ? '\u7f16\u8f91\u95f9\u949f' : '\u65b0\u5efa\u95f9\u949f',
        ),
        backgroundColor: Colors.transparent,
        foregroundColor: kBrandTextPrimary,
        elevation: 0,
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: kDialScreenPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GlassPanel(
                    child: Semantics(
                      container: true,
                      label: '响铃时间',
                      value: timeStr,
                      child: TimeLens(
                        child: Row(
                          children: [
                            for (final hours in [true, false]) ...[
                              if (!hours)
                                const Text(
                                  ':',
                                  style: TextStyle(
                                    fontSize: 32,
                                    color: kDialLight,
                                  ),
                                ),
                              Expanded(
                                child: Semantics(
                                  label: hours ? '小时' : '分钟',
                                  child: _TimeWheel(
                                    controller: hours
                                        ? _hourController
                                        : _minuteController,
                                    itemCount: hours ? 24 : 60,
                                    onSelectedItemChanged: (v) => setState(() {
                                      if (hours) {
                                        _hour = v;
                                      } else {
                                        _minute = v;
                                      }
                                    }),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: kSpace3),
                  _SectionCard(
                    child: Column(
                      children: [
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          shape: const Border(),
                          leading: const Icon(Icons.repeat_rounded),
                          title: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 8,
                            children: [
                              const Text('重复'),
                              Text(
                                switch (_repeatType) {
                                  RepeatType.once => '一次性 · 响铃一次',
                                  RepeatType.daily => '每天',
                                  RepeatType.singleRest => '单双休',
                                  RepeatType.doubleRest => '双休',
                                  RepeatType.weekdays => '工作日',
                                  RepeatType.weekends => '周末',
                                  RepeatType.custom => '自定义',
                                },
                                style: const TextStyle(
                                  fontSize: 15,
                                  color: kBrandTextSecondary,
                                ),
                              ),
                            ],
                          ),
                          children: [
                            // Week type dropdown — drives RepeatPicker selection
                            _WeekTypeDropdown(
                              value: _repeatType,
                              onChanged: (type) {
                                setState(() {
                                  _repeatType = type;
                                  // Auto-set selectedDays based on dropdown choice.
                                  // Each case ends with break to avoid fall-through.
                                  switch (type) {
                                    case RepeatType.once:
                                      _selectedDays = [];
                                      break;
                                    case RepeatType.daily:
                                      _selectedDays = [1, 2, 3, 4, 5, 6, 7];
                                      break;
                                    case RepeatType.weekdays:
                                      _selectedDays = [1, 2, 3, 4, 5];
                                      break;
                                    case RepeatType.weekends:
                                      _selectedDays = [6, 7];
                                      break;
                                    case RepeatType.singleRest:
                                      _selectedDays = [1, 2, 3, 4, 5, 6];
                                      break;
                                    case RepeatType.doubleRest:
                                      _selectedDays = [1, 2, 3, 4, 5];
                                      break;
                                    case RepeatType.custom:
                                      // Keep current selection for custom
                                      break;
                                  }
                                });
                              },
                            ),
                            const SizedBox(height: kSpace3),
                            RepeatPicker(
                              selectedDays: _selectedDays,
                              onChanged: (days) {
                                setState(() {
                                  _selectedDays = days;
                                  // Auto-infer repeatType from selected days
                                  if (days.isEmpty) {
                                    _repeatType = RepeatType.once;
                                  } else if (days.length == 7 &&
                                      days.every(
                                        (d) =>
                                            [1, 2, 3, 4, 5, 6, 7].contains(d),
                                      )) {
                                    _repeatType = RepeatType.daily;
                                  } else if (days.length == 6 &&
                                      days.every((d) => d >= 1 && d <= 6)) {
                                    // Mon-Sat selected → singleRest (single-week gets 1 day off)
                                    _repeatType = RepeatType.singleRest;
                                  } else if (days.length == 5 &&
                                      days.every((d) => d >= 1 && d <= 5)) {
                                    // Mon-Fri → could be weekdays or doubleRest
                                    // Prefer doubleRest as it's the more common alarm pattern
                                    _repeatType = RepeatType.doubleRest;
                                  } else if (days.length == 2 &&
                                      days.contains(6) &&
                                      days.contains(7)) {
                                    _repeatType = RepeatType.weekends;
                                  } else {
                                    _repeatType = RepeatType.custom;
                                  }
                                });
                              },
                            ),
                          ],
                        ),
                        if (_repeatType == RepeatType.singleRest) ...[
                          const Divider(
                            height: 1,
                            thickness: .7,
                            color: Color(0x99FFFFFF),
                          ),
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            shape: const Border(),
                            maintainState: true,
                            leading: const Icon(Icons.calendar_today_outlined),
                            title: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              spacing: 8,
                              children: [
                                const Text('周六时间'),
                                Text(
                                  '${_saturdayHour.toString().padLeft(2, "0")}:${_saturdayMinute.toString().padLeft(2, "0")}',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    color: kBrandTextSecondary,
                                  ),
                                ),
                              ],
                            ),
                            children: [
                              TimeLens(
                                compact: true,
                                child: Row(
                                  children: [
                                    for (final hours in [true, false]) ...[
                                      if (!hours)
                                        const Text(
                                          ':',
                                          style: TextStyle(
                                            fontSize: 32,
                                            color: kDialLight,
                                          ),
                                        ),
                                      Expanded(
                                        child: Semantics(
                                          label: hours ? '小时' : '分钟',
                                          child: _TimeWheel(
                                            controller: hours
                                                ? _satHourController
                                                : _satMinuteController,
                                            itemCount: hours ? 24 : 60,
                                            onSelectedItemChanged: (v) =>
                                                setState(() {
                                                  if (hours) {
                                                    _saturdayHour = v;
                                                  } else {
                                                    _saturdayMinute = v;
                                                  }
                                                }),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                        const Divider(
                          height: 1,
                          thickness: .7,
                          color: Color(0x99FFFFFF),
                        ),
                        TextField(
                          controller: _labelController,
                          decoration: const InputDecoration(
                            prefixIconConstraints: BoxConstraints(minWidth: 40),
                            prefixIcon: Padding(
                              padding: EdgeInsets.only(right: 16),
                              child: Icon(Icons.sell_outlined),
                            ),
                            contentPadding: EdgeInsets.symmetric(vertical: 12),
                            isDense: true,
                            hintText:
                                '\u4f8b\u5982\uff1a\u8d77\u5e8a\u3001\u4e0a\u73ed',
                            border: InputBorder.none,
                            hintStyle: TextStyle(
                              color: kBrandOutline,
                              fontSize: 15,
                            ),
                          ),
                          style: const TextStyle(
                            fontSize: 15,
                            color: kBrandTextPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: kSpace3),
                  _SectionCard(
                    child: Column(
                      children: [
                        InkWell(
                          onTap: _showRingtonePicker,
                          borderRadius: BorderRadius.circular(kRadiusMd),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.music_note_outlined,
                                  color: kBrandTextPrimary,
                                ),
                                const SizedBox(width: 16),
                                const Expanded(
                                  child: Text(
                                    '铃声',
                                    style: TextStyle(fontSize: 16),
                                  ),
                                ),
                                const SizedBox(width: kSpace2),
                                Flexible(
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          _ringtoneTitle,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            color: kBrandTextSecondary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: kSpace1),
                                      const Icon(
                                        Icons.chevron_right,
                                        color: kBrandOutline,
                                        size: 18,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(
                          height: 1,
                          thickness: .7,
                          color: Color(0x99FFFFFF),
                        ),
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          shape: const Border(),
                          leading: const Icon(Icons.task_alt),
                          title: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 8,
                            children: [
                              const Text('关闭任务'),
                              Text(
                                switch (_taskType) {
                                  AlarmTaskType.none => '无',
                                  AlarmTaskType.math => '算术题',
                                  AlarmTaskType.sequence => '顺序',
                                },
                                style: const TextStyle(
                                  fontSize: 15,
                                  color: kBrandTextSecondary,
                                ),
                              ),
                            ],
                          ),
                          children: [
                            Text(
                              '响铃时需要完成任务才能关闭闹钟',
                              style: TextStyle(
                                fontSize: 12,
                                color: kBrandTextSecondary,
                              ),
                            ),
                            const SizedBox(height: kSpace3),
                            Row(
                              children: [
                                Expanded(
                                  child: _TaskTypeChip(
                                    label: '无',
                                    icon: Icons.alarm_off_rounded,
                                    selected: _taskType == AlarmTaskType.none,
                                    onTap: () => setState(
                                      () => _taskType = AlarmTaskType.none,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: kSpace2),
                                Expanded(
                                  child: _TaskTypeChip(
                                    label: '算术题',
                                    icon: Icons.calculate_rounded,
                                    selected: _taskType == AlarmTaskType.math,
                                    onTap: () => setState(
                                      () => _taskType = AlarmTaskType.math,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: kSpace3),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(
              kSpace5,
              kSpace2,
              kSpace5,
              kSpace3,
            ),
            child: SizedBox(
              width: double.infinity,
              child: GlassAction(
                label: _saving ? '正在保存…' : '保存',

                onPressed: _saving ? null : _save,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Roller wheel picker for hour / minute ─────────────────────────────────
//
class _TimeWheel extends StatelessWidget {
  final FixedExtentScrollController controller;
  final int itemCount;

  final ValueChanged<int> onSelectedItemChanged;

  const _TimeWheel({
    required this.controller,
    required this.itemCount,

    required this.onSelectedItemChanged,
  });

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (_) => true, // Suppress overscroll glow
      child: CupertinoPicker(
        scrollController: controller,
        itemExtent: wheelExtent(context),
        diameterRatio: 1.65,
        squeeze: 1.0,
        useMagnifier: true,
        magnification: wheelZoom,
        offAxisFraction: 0.0,
        looping: true,
        selectionOverlay: null,
        onSelectedItemChanged: onSelectedItemChanged,
        children: List<Widget>.generate(itemCount, (index) {
          return _WheelItem(value: index);
        }),
      ),
    );
  }
}

/// A single item inside the wheel.  It simply renders the padded number —
/// the CupertinoPicker's magnifier + selectionOverlay handle the visual
/// distinction between the selected row and its neighbours.
class _WheelItem extends StatelessWidget {
  final int value;

  const _WheelItem({required this.value});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        value.toString().padLeft(2, '0'),
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w500,
          color: kBrandTextPrimary,
          fontFeatures: const [FontFeature.tabularFigures()],
          letterSpacing: -0.5,
        ),
      ),
    );
  }
}

// ── Shared section card wrapping ───────────────────────────────────────────

class _SectionCard extends StatelessWidget {
  final Widget child;
  const _SectionCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: contentSurfaceDecoration(
        context,
        radius: 18,
        borderWidth: .5,
      ),
      child: child,
    );
  }
}

// ── Week type dropdown ─────────────────────────────────────────────────────

class _WeekTypeDropdown extends StatelessWidget {
  final RepeatType value;
  final ValueChanged<RepeatType> onChanged;

  const _WeekTypeDropdown({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    // Map legacy types to display types for the dropdown.
    // All RepeatType values are now represented in the menu, so each maps to itself.
    final displayValue = _toDisplayType(value);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: kSpace3, vertical: 2),
      decoration: BoxDecoration(
        color: kBrandSurfaceAlt,
        borderRadius: BorderRadius.circular(kRadiusSm),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<RepeatType>(
          value: displayValue,
          isDense: true,
          isExpanded: true,
          icon: const Icon(
            Icons.expand_more_rounded,
            color: kBrandTextSecondary,
          ),
          style: const TextStyle(fontSize: 14, color: kBrandTextPrimary),
          items: const [
            DropdownMenuItem(value: RepeatType.once, child: Text('一次性 · 响铃一次')),
            DropdownMenuItem(
              value: RepeatType.daily,
              child: Text('每天 · 周一至周日'),
            ),
            DropdownMenuItem(
              value: RepeatType.weekdays,
              child: Text('工作日 · 周一至周五'),
            ),
            DropdownMenuItem(
              value: RepeatType.weekends,
              child: Text('周末 · 周六日'),
            ),
            DropdownMenuItem(
              value: RepeatType.singleRest,
              child: Text('单双休 · 单周休一天'),
            ),
            DropdownMenuItem(
              value: RepeatType.doubleRest,
              child: Text('仅双休 · 周末全休'),
            ),
            DropdownMenuItem(
              value: RepeatType.custom,
              child: Text('自定义 · 手动选择'),
            ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  /// Map any RepeatType to a value that exists in the dropdown menu.
  /// All types are now represented in the menu, so this is the identity map.
  static RepeatType _toDisplayType(RepeatType type) => type;
}

// ── Task type chip ─────────────────────────────────────────────
class _TaskTypeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _TaskTypeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: kSpace3,
          horizontal: kSpace3,
        ),
        decoration: BoxDecoration(
          color: selected
              ? kBrandCopper.withValues(alpha: 0.12)
              : kBrandSurfaceAlt,
          borderRadius: BorderRadius.circular(kRadiusSm),
          border: Border.all(
            color: selected ? kBrandCopper : kBrandOutlineVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? kBrandCopper : kBrandTextSecondary,
            ),
            const SizedBox(width: kSpace1),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? kBrandCopper : kBrandTextSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

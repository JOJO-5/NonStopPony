import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';

enum _PermissionState { checking, available, denied, unavailable }

/// The ability to use an exact alarm is not a guarantee of audible playback.
class ExactAlarmPermissionTile extends StatefulWidget {
  const ExactAlarmPermissionTile({super.key});

  @override
  State<ExactAlarmPermissionTile> createState() =>
      _ExactAlarmPermissionTileState();
}

class _ExactAlarmPermissionTileState extends State<ExactAlarmPermissionTile>
    with WidgetsBindingObserver {
  static const _settings = MethodChannel('com.example.alarm_clock/settings');
  static const _settingsLaunchGracePeriod = Duration(milliseconds: 750);

  _PermissionState _state = _PermissionState.checking;
  int _generation = 0;
  bool _opening = false;
  bool _refreshing = false;
  bool _showManualInstructions = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final generation = ++_generation;
    setState(() => _refreshing = true);
    bool? available;
    try {
      available = await _settings.invokeMethod<bool>('canScheduleExactAlarms');
    } on PlatformException {
      // A failing OEM platform call is unknown, not a denial.
    } on MissingPluginException {
      // The channel is unavailable.
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _refreshing = false;
      if (available == true) _showManualInstructions = false;
      _state = switch (available) {
        true => _PermissionState.available,
        false => _PermissionState.denied,
        null => _PermissionState.unavailable,
      };
    });
  }

  Future<void> _onTap() async {
    if (_opening || _refreshing) return;
    if (_state != _PermissionState.denied) {
      await _refresh();
      return;
    }

    setState(() {
      _opening = true;
      _showManualInstructions = true;
    });
    try {
      final opened = await _settings.invokeMethod<bool>(
        'openExactAlarmSettings',
      );
      if (opened == true && mounted) {
        // The system can acknowledge the launch before it takes focus.
        await Future<void>.delayed(_settingsLaunchGracePeriod);
      }
    } on PlatformException {
      // The manual instructions are already visible.
    } on MissingPluginException {
      // The manual instructions are already visible.
    }
    if (!mounted) return;
    await _refresh();
    if (mounted) setState(() => _opening = false);
  }

  @override
  Widget build(BuildContext context) {
    final available = _state == _PermissionState.available;
    final needsAction =
        _state == _PermissionState.denied ||
        _state == _PermissionState.unavailable;
    final description = switch (_state) {
      _PermissionState.checking => '正在检测…',
      _PermissionState.available => '系统允许精确排程',
      _PermissionState.denied => '未授权 · 点此打开系统设置',
      _PermissionState.unavailable => '无法检测 · 点此重试',
    };
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: kBrandTextPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadiusSm),
        ),
        padding: const EdgeInsets.all(kSpace2),
        minimumSize: const Size(48, 48),
        side: needsAction
            ? const BorderSide(color: kBrandCopperDeep)
            : BorderSide.none,
        backgroundColor: needsAction ? kBrandSurface : Colors.transparent,
      ),
      onPressed: _opening || _refreshing || _state == _PermissionState.checking
          ? null
          : _onTap,
      child: Row(
        children: [
          const Icon(Icons.alarm_rounded, size: 20, color: kBrandCopper),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: kSpace2,
                  runSpacing: kSpace1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      '精确闹钟权限',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (available)
                      const Text(
                        '✓ 已可用',
                        style: TextStyle(
                          color: kBrandCopperDeep,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  MediaQuery.textScalerOf(context).scale(13) > 19
                      ? description.replaceFirst(' · ', '\n')
                      : description,
                  style: TextStyle(
                    color: needsAction ? kBrandCopperDeep : kBrandTextSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                if (_showManualInstructions)
                  Text(
                    '如果没有打开授权页面，可在系统设置中搜索「闹钟和提醒」。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          if (_state == _PermissionState.denied)
            const Icon(Icons.chevron_right, size: 18)
          else if (_state == _PermissionState.unavailable)
            const Icon(Icons.refresh, size: 18),
        ],
      ),
    );
  }
}

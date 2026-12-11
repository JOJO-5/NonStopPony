import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  _PermissionState _state = _PermissionState.checking;
  int _generation = 0;
  bool _opening = false;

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
      _state = switch (available) {
        true => _PermissionState.available,
        false => _PermissionState.denied,
        null => _PermissionState.unavailable,
      };
    });
  }

  Future<void> _onTap() async {
    if (_opening) return;
    if (_state != _PermissionState.denied) {
      await _refresh();
      return;
    }

    setState(() => _opening = true);
    bool? opened;
    try {
      opened = await _settings.invokeMethod<bool>('openExactAlarmSettings');
    } on PlatformException {
      // Recheck before displaying the OEM fallback.
    } on MissingPluginException {
      // Recheck before displaying the OEM fallback.
    }
    if (!mounted) return;
    setState(() => _opening = false);
    if (opened == true) return; // Refresh after returning from Android Settings.

    await _refresh();
    if (!mounted || _state == _PermissionState.available) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('未找到系统授权页面。可在系统设置中搜索「闹钟和提醒」。'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final description = switch (_state) {
      _PermissionState.checking => '正在检测…',
      _PermissionState.available => '已可用 · 系统允许精确排程',
      _PermissionState.denied => '未授权 · 点此打开系统设置',
      _PermissionState.unavailable => '无法检测 · 点此重试',
    };
    return OutlinedButton(
      onPressed: _opening || _state == _PermissionState.checking ? null : _onTap,
      child: Row(
        children: [
          const Icon(Icons.alarm_rounded, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('精确闹钟权限'),
                Text(description, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          if (_state == _PermissionState.denied)
            const Icon(Icons.chevron_right, size: 18),
        ],
      ),
    );
  }
}

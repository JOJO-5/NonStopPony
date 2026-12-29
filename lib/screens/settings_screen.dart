import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/schedule_provider.dart';
import '../providers/water_motion.dart';
import '../models/week_schedule.dart';
import '../services/alarm_notification_service.dart';
import '../services/holiday_service.dart';
import '../services/settings_preferences_service.dart';
import '../utils/date_utils.dart';
import '../screens/ringtone_picker_screen.dart';
import '../screens/about_screen.dart';
import '../widgets/content_surface.dart';
import '../widgets/exact_alarm_permission_tile.dart';
import '../widgets/dial_interface.dart';
import '../widgets/release_update_panel.dart';
import '../app.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _ringtoneUri = SettingsPreferencesService.defaultRingtoneUri;
  String _ringtoneTitle = SettingsPreferencesService.defaultRingtoneTitle;
  bool _ringtoneLoaded = false;

  // Switch states
  bool _volumeRamp = true;
  bool _vibration = true;
  bool _nightMode = false;
  bool _syncingHolidays = false;
  String? _holidaySyncStatus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<ScheduleProvider>();
      if (!provider.loaded) {
        provider.loadOverrides();
      }
      _loadRingtonePref();
    });
  }

  Future<void> _loadRingtonePref() async {
    final uri = await SettingsPreferencesService.getRingtoneUri();
    final title = await SettingsPreferencesService.getRingtoneTitle();
    if (mounted) {
      setState(() {
        _ringtoneUri = uri;
        _ringtoneTitle = title;
        _ringtoneLoaded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final motion = context.watch<WaterMotion?>();
    final paused =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.highContrastOf(context);
    return Scaffold(
      body: SafeArea(
        child: Consumer<ScheduleProvider>(
          builder: (context, provider, _) {
            if (!provider.loaded) {
              return const Center(
                child: CircularProgressIndicator(color: kBrandCopper),
              );
            }
            final now = DateTime.now();
            return SingleChildScrollView(
              key: const PageStorageKey<String>('settings-scroll'),
              padding: kDialScreenPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const DialHeading('闹钟设置'),
                  const SizedBox(height: kSpace4),
                  if (defaultTargetPlatform == TargetPlatform.android) ...[
                    const _Card(
                      title: '响铃权限',
                      child: ExactAlarmPermissionTile(),
                    ),
                    const SizedBox(height: kSpace3),
                  ],
                  _Card(
                    title: '常用设置',
                    child: Column(
                      children: [
                        _buildRingtoneSection(context),
                        const _Divider(),
                        _Details(
                          icon: Icons.calendar_today_outlined,
                          label: '当前周',
                          value:
                              provider.resolveWeekType(
                                    now.year,
                                    now.month,
                                    ((now.day - 1) ~/ 7) + 1,
                                  ) ==
                                  WeekType.single
                              ? '单休'
                              : '双休',
                          child: _buildWeekTypeSection(context, provider),
                        ),
                        const _Divider(),
                        _Details(
                          icon: Icons.event_note_outlined,
                          label: '节假日管理',
                          child: _buildHolidaySection(context),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: kSpace3),
                  if (motion != null) ...[
                    _Card(
                      title: '外观',
                      child: Column(
                        children: [
                          if (WaterMotion.supported) ...[
                            _SwitchTile(
                              label: '重力水纹',
                              icon: Icons.waves_rounded,
                              subtitle: paused ? '已按系统辅助功能设置暂停' : null,
                              value: motion.enabled,
                              onChanged: motion.setEnabled,
                            ),
                            const _Divider(),
                          ],
                          _SwitchTile(
                            label: '流水动效',
                            icon: Icons.play_circle_outline,
                            subtitle: paused ? '已按系统辅助功能设置暂停' : null,
                            value: motion.flow,
                            onChanged: motion.setFlow,
                          ),
                          const _Divider(),
                          _SwitchTile(
                            label: '随时间变色',
                            icon: Icons.tonality,
                            subtitle: MediaQuery.highContrastOf(context)
                                ? '高对比度模式下暂停'
                                : null,
                            value: motion.followTime,
                            onChanged: motion.setFollowTime,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: kSpace4),
                  ],
                  _Card(
                    title: '其他',
                    child: Column(
                      children: [
                        _buildTroubleshootingSection(context),
                        if (!kIsWeb &&
                            defaultTargetPlatform ==
                                TargetPlatform.android) ...[
                          const _Divider(),
                          const _Details(
                            icon: Icons.system_update_alt,
                            label: '应用更新',
                            keepAlive: true,
                            child: Material(
                              type: MaterialType.transparency,
                              child: ReleaseUpdatePanel(),
                            ),
                          ),
                        ],
                        const _Divider(),
                        _buildAboutSection(context),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildTroubleshootingSection(BuildContext context) {
    return _Details(
      icon: Icons.build_outlined,
      label: '响铃排障',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPermissionSection(context),
          const _Divider(),
          _buildDiagnosticSection(context),
          const SizedBox(height: kSpace3),
          const _Divider(),
          const SizedBox(height: kSpace3),
          _buildMiuiSection(context),
        ],
      ),
    );
  }

  // ── Week type ─────────────────────────────────────────────────────────

  Widget _buildWeekTypeSection(
    BuildContext context,
    ScheduleProvider provider,
  ) {
    final now = DateTime.now();
    final weekOfMonth = ((now.day - 1) ~/ 7) + 1;
    final resolvedType = provider.resolveWeekType(
      now.year,
      now.month,
      weekOfMonth,
    );
    final hasOverride = provider.overrides.cast<WeekSchedule?>().any(
      (o) =>
          o!.year == now.year &&
          o.month == now.month &&
          o.weekOfMonth == weekOfMonth,
    );
    final autoType = autoWeekType(now);
    final autoLabel = autoType == WeekType.single ? '单休周' : '双休周';
    final source = hasOverride ? '手动设置' : '联动调整';

    return _SettingsSection(
      title: '本周排班',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: kSpace2,
            runSpacing: kSpace2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                currentWeekRangeLabel(now),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: kBrandTextPrimary,
                ),
              ),
              Text(
                resolvedType == autoType
                    ? (hasOverride ? '手动设置 · 与自动一致' : '自动排班')
                    : '$source · 自动为$autoLabel',
                style: const TextStyle(
                  fontSize: 13,
                  color: kBrandTextSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: kSpace3),
          Wrap(
            spacing: kSpace2,
            runSpacing: kSpace2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _TypeChip(
                label: '单休周',
                active: resolvedType == WeekType.single,
                activeColor: kBrandCopper,
                onTap: () => provider.setOverride(
                  now.year,
                  now.month,
                  weekOfMonth,
                  WeekType.single,
                ),
              ),
              _TypeChip(
                label: '双休周',
                active: resolvedType == WeekType.double,
                activeColor: kSemanticSuccess,
                onTap: () => provider.setOverride(
                  now.year,
                  now.month,
                  weekOfMonth,
                  WeekType.double,
                ),
              ),
              if (hasOverride)
                _TypeChip(
                  label: '清除',
                  active: false,
                  activeColor: kBrandTextSecondary,
                  onTap: () =>
                      provider.removeOverride(now.year, now.month, weekOfMonth),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Holiday sync ─────────────────────────────────────────────────────

  Future<void> _syncHolidays() async {
    setState(() {
      _syncingHolidays = true;
      _holidaySyncStatus = null;
    });
    try {
      final year = DateTime.now().year;
      final results = await Future.wait([
        HolidayService.syncYear(year),
        HolidayService.syncYear(year + 1),
      ]);
      if (!mounted) return;
      setState(
        () => _holidaySyncStatus = results.map(_describeHolidaySync).join('\n'),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _holidaySyncStatus = '同步失败，请稍后重试；已有节假日数据保留。');
      }
    } finally {
      if (mounted) setState(() => _syncingHolidays = false);
    }
  }

  String _describeHolidaySync(HolidaySyncResult result) {
    final prefix = '${result.year} 年';
    return switch (result.source) {
      HolidayDataSource.network => '$prefix：已同步 ${result.count} 条',
      HolidayDataSource.cache => '$prefix：联网更新失败，保留 ${result.count} 条缓存',
      HolidayDataSource.bundled => '$prefix：联网更新失败，使用 ${result.count} 条内置数据',
      HolidayDataSource.unavailable =>
        '$prefix：暂无可用数据（${result.error ?? '请稍后重试'}）',
    };
  }

  Widget _buildHolidaySection(BuildContext context) {
    return _SettingsSection(
      title: '法定节假日',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '自动同步国家法定节假日和调休安排',
            style: TextStyle(fontSize: 13, color: kBrandTextSecondary),
          ),
          const SizedBox(height: 2),
          const Text(
            '假期日闹钟不响，补班日闹钟照常响',
            style: TextStyle(
              fontSize: 13,
              color: kBrandCopper,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: kSpace3),
          if (_holidaySyncStatus != null) ...[
            Text(
              _holidaySyncStatus!,
              style: const TextStyle(fontSize: 13, color: kBrandTextSecondary),
            ),
            const SizedBox(height: kSpace2),
          ],
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _syncingHolidays ? null : _syncHolidays,
              icon: const Icon(Icons.cloud_download_rounded, size: 18),
              label: Text(_syncingHolidays ? '正在同步…' : '立即同步节假日数据'),
              style: OutlinedButton.styleFrom(
                foregroundColor: kBrandCopper,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(kRadiusSm),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Ringtone ──────────────────────────────────────────────────────────────────

  Widget _buildRingtoneSection(BuildContext context) {
    final subtitle = !_ringtoneLoaded
        ? '加载中…'
        : _ringtoneUri == SettingsPreferencesService.defaultRingtoneUri
        ? _ringtoneTitle
        : _ringtoneTitle.length > 12
        ? '${_ringtoneTitle.substring(0, 12)}…'
        : _ringtoneTitle;

    return Column(
      children: [
        _RowTile(
          label: '默认铃声',
          subtitle: subtitle,
          trailing: const Icon(
            Icons.chevron_right,
            color: kBrandOutline,
            size: 18,
          ),
          onTap: () async {
            final result = await Navigator.push<RingtoneSelection>(
              context,
              PageRouteBuilder(
                opaque: true,
                pageBuilder: (_, _, _) => RingtonePickerScreen(
                  currentRingtone: _ringtoneUri,
                  currentRingtoneTitle: _ringtoneTitle,
                ),
                transitionsBuilder: (_, animation, _, child) =>
                    FadeTransition(opacity: animation, child: child),
                transitionDuration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : kMotionBase,
              ),
            );
            if (result != null && mounted) {
              await SettingsPreferencesService.setRingtone(
                result.uri,
                result.title,
              );
              setState(() {
                _ringtoneUri = result.uri;
                _ringtoneTitle = result.title;
              });
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('默认铃声已设为「${result.title}」'),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 2),
                    backgroundColor: kSemanticSuccess,
                  ),
                );
              }
            }
          },
        ),
        const _Divider(),
        _Details(
          icon: Icons.tune,
          label: '响铃偏好',
          child: Column(
            children: [
              _SwitchTile(
                label: '渐强',
                subtitle: '闹钟响起时逐渐增大音量',
                value: _volumeRamp,
                onChanged: (v) => setState(() => _volumeRamp = v),
              ),
              const _Divider(),
              _SwitchTile(
                label: '震动',
                value: _vibration,
                onChanged: (v) => setState(() => _vibration = v),
              ),
              const _Divider(),
              _SwitchTile(
                label: '夜间模式',
                subtitle: '23:00–07:00 静音',
                value: _nightMode,
                onChanged: (v) => setState(() => _nightMode = v),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Notification diag ──────────────────────────────────────────────────

  Widget _buildDiagnosticSection(BuildContext context) {
    return _SettingsSection(
      title: '通知测试',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '如果闹钟没有响，可能是系统通知权限未开启',
            style: TextStyle(fontSize: 13, color: kBrandTextSecondary),
          ),
          const SizedBox(height: kSpace3),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _testNotification,
              icon: const Icon(Icons.notifications_active_rounded, size: 18),
              label: const Text('测试通知'),
              style: OutlinedButton.styleFrom(
                foregroundColor: kBrandCopper,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(kRadiusSm),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _testNotification() {
    try {
      AlarmNotificationService().showAlarmNotification(
        alarmId: -1,
        title: '测试通知',
        body: '如果能看到这条通知，说明通知权限和铃声都正常',
      );
    } catch (e) {
      debugPrint('Test notification error: $e');
    }
  }

  // ── Permission status ────────────────────────────────────────────────

  Widget _buildPermissionSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PermissionButton(
          icon: Icons.notifications_rounded,
          label: '通知权限',
          desc: '接收闹钟响铃通知',
          onTap: () async {
            final plugin = AlarmNotificationService();
            await plugin.requestAndroidPermissions(includeExactAlarm: false);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('已请求通知权限，请查看系统弹窗'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          },
        ),
        const _Divider(),
        _PermissionButton(
          icon: Icons.battery_charging_full,
          label: '忽略电池优化',
          desc: '避免系统在后台杀死闹钟进程',
          onTap: () async {
            final plugin = AlarmNotificationService();
            await plugin.requestIgnoreBatteryOptimizations();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('已请求电池优化白名单'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          },
        ),
      ],
    );
  }

  // ── MIUI diag ──────────────────────────────────────────────────────────

  Widget _buildMiuiSection(BuildContext context) {
    return _SettingsSection(
      title: '安卓设备设置',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '小米/HyperOS 设备需额外配置以下三项',
            style: TextStyle(fontSize: 13, color: kBrandTextSecondary),
          ),
          const SizedBox(height: kSpace3),
          _DiagStep(
            num: '1',
            title: '关闭电池优化',
            desc: '设置 → 应用设置 → 战马闹钟 → 省电策略 → 无限制',
          ),
          const SizedBox(height: kSpace2),
          _DiagStep(
            num: '2',
            title: '开启自启动',
            desc: '设置 → 应用设置 → 战马闹钟 → 自启动 → 开启',
          ),
          const SizedBox(height: kSpace2),
          _DiagStep(
            num: '3',
            title: '闹钟精确权限',
            desc: '设置 → 应用设置 → 战马闹钟 → 其他权限 → 闹钟权限 → 允许',
          ),
          const SizedBox(height: kSpace3),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _openAppSettings,
              icon: const Icon(Icons.settings_rounded, size: 16),
              label: const Text('打开系统应用设置'),
              style: OutlinedButton.styleFrom(
                foregroundColor: kBrandCopper,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(kRadiusSm),
                ),
              ),
            ),
          ),
          const SizedBox(height: kSpace2),
          _PermissionButton(
            icon: Icons.open_in_new_rounded,
            label: '后台弹出界面',
            desc: '应用详情 → 其他权限 → 开启「后台弹出界面」',
            onTap: _openMiuiPermissionEditor,
          ),
          const SizedBox(height: kSpace2),
          _PermissionButton(
            icon: Icons.lock_outline_rounded,
            label: '锁屏显示',
            desc: '应用详情 → 其他权限 → 开启「锁屏显示」',
            onTap: _openMiuiPermissionEditor,
          ),
          const SizedBox(height: kSpace2),
          _RowTile(
            label: '锁屏全屏显示',
            subtitle: 'Android 14+ 全屏通知权限，开启后闹钟可在锁屏弹出全屏界面',
            trailing: const Icon(
              Icons.open_in_new_rounded,
              color: kBrandCopper,
              size: 18,
            ),
            onTap: _openFullScreenIntentSettings,
          ),
          const SizedBox(height: kSpace3),
        ],
      ),
    );
  }

  void _openAppSettings() {
    try {
      const channel = MethodChannel('com.example.alarm_clock/settings');
      channel.invokeMethod('openAppSettings');
    } catch (e) {
      debugPrint('Failed to open app settings: $e');
    }
  }

  void _openFullScreenIntentSettings() {
    try {
      const channel = MethodChannel('com.example.alarm_clock/settings');
      channel.invokeMethod('openFullScreenIntentSettings');
    } catch (e) {
      debugPrint('Failed to open full screen intent settings: $e');
    }
  }

  void _openMiuiPermissionEditor() {
    try {
      const channel = MethodChannel('com.example.alarm_clock/settings');
      channel.invokeMethod('openMiuiPermissionEditor');
    } catch (e) {
      debugPrint('Failed to open MIUI permission editor: $e');
    }
  }

  // ── About ──────────────────────────────────────────────────────────────

  Widget _buildAboutSection(BuildContext context) {
    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          PageRouteBuilder(
            opaque: true,
            pageBuilder: (_, _, _) => const AboutScreen(),
            transitionsBuilder: (_, animation, _, child) =>
                FadeTransition(opacity: animation, child: child),
            transitionDuration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : kMotionBase,
          ),
        );
      },
      borderRadius: BorderRadius.circular(kRadiusMd),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          children: [
            const Icon(Icons.info_outline, color: kBrandCopper),
            const SizedBox(width: 12),
            const Expanded(child: Text('关于战马闹钟')),
            const Text(
              kAppVersion,
              style: TextStyle(color: kBrandTextSecondary),
            ),
            const Icon(Icons.chevron_right, color: kBrandTextSecondary),
          ],
        ),
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({
    this.keepAlive = false,
    required this.label,
    required this.icon,
    required this.child,
    this.value,
  });
  final String label;
  final IconData icon;
  final Widget child;
  final String? value;
  final bool keepAlive;
  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: PageStorageKey(label),
    maintainState: keepAlive,
    tilePadding: EdgeInsets.zero,
    shape: const Border(),
    collapsedShape: const Border(),
    leading: Icon(icon, color: kBrandCopper, size: 22),
    title: Wrap(
      alignment: WrapAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 15, color: kBrandTextPrimary),
        ),
        if (value != null)
          Text(
            value!,
            style: const TextStyle(fontSize: 14, color: kBrandTextSecondary),
          ),
      ],
    ),

    childrenPadding: const EdgeInsets.only(bottom: 10),
    children: [child],
  );
}
// ── Shared widgets ──────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  final String? title;
  final Widget child;
  const _Card({this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 6),
            child: _SettingsTitle(title!),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: contentSurfaceDecoration(
            context,
            radius: 18,
            borderWidth: .5,
          ),
          child: child,
        ),
      ],
    );
  }
}

class _SettingsTitle extends StatelessWidget {
  const _SettingsTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: kBrandTextPrimary,
      ),
    ),
  );
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: kBrandCopperDeep,
          ),
        ),
      ),
      const SizedBox(height: kSpace2),
      child,
    ],
  );
}

class _RowTile extends StatelessWidget {
  final String label;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  const _RowTile({
    required this.label,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(kRadiusSm),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: kSpace2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Icon(
              Icons.music_note_outlined,
              size: 22,
              color: kBrandCopper,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 14,
                      color: kBrandTextPrimary,
                    ),
                  ),
                  if (subtitle case final subtitle?)
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: kBrandTextSecondary,
                      ),
                    ),
                ],
              ),
            ),
            if (trailing case final trailing?) trailing,
          ],
        ),
      ),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  final IconData? icon;
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _SwitchTile({
    this.icon,
    required this.label,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 22, color: kBrandCopper),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 14, color: kBrandTextPrimary),
              ),
              if (subtitle case final subtitle?)
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: kBrandTextSecondary,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: kSpace2),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.zero,
    child: Divider(height: 1, thickness: .6, color: Color(0x66395660)),
  );
}

class _TypeChip extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;
  const _TypeChip({
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: active,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(kRadiusSm),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          width: 48 + MediaQuery.textScalerOf(context).scale(12) * 3,
          padding: const EdgeInsets.symmetric(horizontal: kSpace2, vertical: 6),
          decoration: BoxDecoration(
            color: active ? activeColor : activeColor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(kRadiusSm),
            border: Border.all(
              color: active ? activeColor : activeColor.withValues(alpha: 0.25),
              width: 0.5,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (active) ...[
                const Icon(Icons.check_rounded, size: 16, color: Colors.white),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: active ? Colors.white : activeColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiagStep extends StatelessWidget {
  final String num;
  final String title;
  final String desc;
  const _DiagStep({required this.num, required this.title, required this.desc});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: kBrandCopper.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Center(
            child: Text(
              num,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: kBrandCopper,
              ),
            ),
          ),
        ),
        const SizedBox(width: kSpace2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: kBrandTextPrimary,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                desc,
                style: const TextStyle(
                  fontSize: 11,
                  color: kBrandTextSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Permission action button used in [SettingsScreen._buildPermissionSection].
class _PermissionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String desc;
  final VoidCallback onTap;

  const _PermissionButton({
    required this.icon,
    required this.label,
    required this.desc,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: kBrandTextPrimary,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(
          horizontal: kSpace2,
          vertical: kSpace2,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadiusSm),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: kBrandCopper),
          const SizedBox(width: kSpace2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: kBrandTextPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: kBrandTextSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 18, color: kBrandTextSecondary),
        ],
      ),
    );
  }
}

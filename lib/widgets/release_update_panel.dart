import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/release_update_service.dart';

enum _Operation { idle, checking, downloading, installing }

class ReleaseUpdatePanel extends StatefulWidget {
  const ReleaseUpdatePanel({super.key, this.client});

  final ReleaseUpdateClient? client;

  @override
  State<ReleaseUpdatePanel> createState() => _ReleaseUpdatePanelState();
}

class _ReleaseUpdatePanelState extends State<ReleaseUpdatePanel>
    with WidgetsBindingObserver {
  static const _native = MethodChannel(
    'com.example.alarm_clock/release_update',
  );
  static const _enabledKey = 'release_update_auto_check';
  static const _checkedAtKey = 'release_update_checked_at';
  static const _checkInterval = Duration(hours: 12);
  late final ReleaseUpdateClient _client =
      widget.client ?? ReleaseUpdateClient();

  _Operation _operation = _Operation.idle;
  Timer? _startupCheck;
  ReleaseUpdate? _update;
  String? _verifiedPath;
  bool _autoCheck = true;
  bool _preferencesLoaded = false;
  bool _cancelled = false;
  bool _showInstallSettings = false;
  int _downloaded = 0;
  String? _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadPreferences());
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _autoCheck = prefs.getBool(_enabledKey) ?? true;
        _preferencesLoaded = true;
      });
      _queueCheck();
    } catch (_) {
      // Explicit checks still work when local preferences are unavailable.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _queueCheck();
    } else {
      _startupCheck?.cancel();
    }
  }

  void _queueCheck() {
    _startupCheck?.cancel();
    if (_preferencesLoaded &&
        _autoCheck &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _startupCheck = Timer(const Duration(seconds: 5), () {
        unawaited(_check(automatic: true));
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _startupCheck?.cancel();
    _cancelled = true;
    _client.cancelDownload();
    super.dispose();
  }

  Future<void> _setAutoCheck(bool value) async {
    setState(() => _autoCheck = value);
    _queueCheck();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setBool(_enabledKey, value)) {
        throw const ReleaseUpdateException('preferences');
      }
    } catch (error) {
      if (mounted) setState(() => _status = _message(error));
    }
  }

  Future<void> _check({bool automatic = false}) async {
    if (_operation != _Operation.idle ||
        (automatic && (!_autoCheck || _update != null))) {
      return;
    }
    setState(() {
      _operation = _Operation.checking;
      if (!automatic) _status = '正在检查官方正式版…';
    });
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      try {
        final prefs = await SharedPreferences.getInstance();
        final previous = prefs.getInt(_checkedAtKey);
        if (automatic &&
            (!_autoCheck ||
                WidgetsBinding.instance.lifecycleState !=
                    AppLifecycleState.resumed ||
                (previous != null &&
                    now >= previous &&
                    now - previous < _checkInterval.inMilliseconds))) {
          return;
        }
        if (!await prefs.setInt(_checkedAtKey, now) && automatic) return;
      } catch (_) {
        if (automatic) return;
      }
      if (!mounted) return;
      final update = await _client.check();
      if (!mounted) return;
      if (update?.sha256 != _update?.sha256) {
        await _remove(_verifiedPath);
        _verifiedPath = null;
      }
      if (!mounted) return;
      setState(() {
        _update = update;
        _showInstallSettings = false;
        _status = update == null
            ? '当前已是最新正式版'
            : '发现正式版 ${update.versionName}（${update.versionCode}）';
      });
    } catch (error) {
      if (mounted && !automatic) setState(() => _status = _message(error));
    } finally {
      if (mounted) setState(() => _operation = _Operation.idle);
    }
  }

  Future<void> _download() async {
    final update = _update;
    if (update == null || _operation != _Operation.idle) return;
    setState(() {
      _operation = _Operation.downloading;
      _downloaded = 0;
      _cancelled = false;
      _status = '正在下载 APK…';
    });
    String? staging;
    String? verified;
    try {
      staging = await _native.invokeMethod<String>('prepare');
      if (staging == null) throw const ReleaseUpdateException('unavailable');
      if (_cancelled) return;
      await _client.download(update, File(staging), (bytes) {
        if (mounted && !_cancelled) setState(() => _downloaded = bytes);
      });
      if (_cancelled) return;
      if (mounted) setState(() => _status = '正在校验 APK…');
      verified = await _native.invokeMethod<String>(
        'verify',
        update.archiveArguments(staging),
      );
      if (verified == null) throw const ReleaseUpdateException('corrupt');
      if (mounted && !_cancelled) {
        setState(() {
          _verifiedPath = verified;
          _status = '已校验。点「安装更新」后由系统确认。';
        });
      }
    } catch (error) {
      if (mounted && !_cancelled) setState(() => _status = _message(error));
    } finally {
      await _remove(staging);
      if (!mounted || _cancelled) await _remove(verified);
      if (mounted) {
        setState(() {
          if (_cancelled) _status = '已取消下载，可重新下载。';
          _operation = _Operation.idle;
        });
      }
    }
  }

  void _cancelDownload() {
    setState(() {
      _cancelled = true;
      _status = '正在取消…';
    });
    _client.cancelDownload();
  }

  Future<void> _install() async {
    final update = _update;
    final path = _verifiedPath;
    if (update == null || path == null || _operation != _Operation.idle) {
      return;
    }
    setState(() {
      _operation = _Operation.installing;
      _status = '正在复查 APK 并等待系统确认…';
    });
    try {
      final result = await _native.invokeMethod<String>(
        'install',
        update.archiveArguments(path),
      );
      if (!mounted) return;
      if (result == 'installed') await _remove(path);
      if (!mounted) return;
      setState(() {
        _showInstallSettings = false;
        if (result == 'installed') {
          _verifiedPath = null;
          _update = null;
        }
        _status = switch (result) {
          'installed' => '系统报告安装完成',
          'cancelled' => '已取消安装，可再次安装。',
          _ => '系统未能安装此更新，可重试。',
        };
      });
    } catch (error) {
      final code = _errorCode(error);
      final invalidArchive = {
        'expired',
        'abi',
        'corrupt',
        'package',
        'signature',
        'version',
      }.contains(code);
      if (invalidArchive) await _remove(path);
      if (mounted) {
        setState(() {
          _showInstallSettings = code == 'installPermission';
          if (invalidArchive) _verifiedPath = null;
          _status = _message(error);
        });
      }
    } finally {
      if (mounted) setState(() => _operation = _Operation.idle);
    }
  }

  Future<void> _openInstallSettings() async {
    if (_operation != _Operation.idle) return;
    setState(() => _operation = _Operation.installing);
    try {
      await _native.invokeMethod<void>('openInstallSettings');
      if (mounted) setState(() => _status = '授权后返回，点「安装更新」。');
    } catch (_) {
      if (mounted) setState(() => _status = '无法打开系统安装授权页面。');
    } finally {
      if (mounted) setState(() => _operation = _Operation.idle);
    }
  }

  static Future<void> _remove(String? path) async {
    if (path == null) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // The app cache is also pruned by the native updater after 24 hours.
    }
  }

  static String? _errorCode(Object error) => switch (error) {
    PlatformException() => error.code,
    ReleaseUpdateException() => error.code,
    FormatException() => 'metadata',
    SocketException() || TimeoutException() || HttpException() => 'network',
    FileSystemException() => 'storage',
    _ => null,
  };

  static String _message(Object error) => switch (_errorCode(error)) {
    'preview' => '预览版或草稿不可安装，请等待正式版。',
    'noRelease' => '暂未找到官方正式版，可稍后重试。',
    'metadata' => '正式版信息或校验摘要不完整，已停止更新。',
    'server' => 'GitHub 暂不可用或请求受限，请稍后重试。',
    'network' => '无法连接 GitHub，请检查网络后重试。',
    'storage' => '无法写入应用缓存，请检查可用空间后重试。',
    'abi' => '没有适合此设备架构的正式 APK。',
    'source' => 'APK 下载地址未通过官方来源检查。',
    'corrupt' => 'APK 文件损坏或摘要不符，请重新下载。',
    'expired' => 'APK 缓存已过期或被清理，请重新下载。',
    'package' => 'APK 包名与已安装应用不符。',
    'version' => 'APK 版本不匹配或不高于已安装版本，请重新检查。',
    'signature' => 'APK 签名与当前安装不兼容，已停止更新。',
    'installPermission' => '系统尚未允许战马闹钟安装应用。可手动打开授权设置。',
    'installer' => '无法打开系统安装程序，可稍后重试。',
    'preferences' => '无法保存自动检查设置。',
    _ => '暂时无法更新，可稍后重试。',
  };

  @override
  Widget build(BuildContext context) {
    final operation = _operation;
    final idle = operation == _Operation.idle;
    final update = _update;
    final path = _verifiedPath;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('启动后自动检查正式版'),
          subtitle: const Text('仅检查版本，下载和安装由你确认。'),
          value: _autoCheck,
          onChanged: _preferencesLoaded ? _setAutoCheck : null,
        ),
        if (_status != null) Semantics(liveRegion: true, child: Text(_status!)),
        if (operation == _Operation.downloading && update != null)
          LinearProgressIndicator(
            value: _downloaded / update.size,
            semanticsLabel: 'APK 下载进度',
          ),
        if (operation == _Operation.downloading)
          TextButton(
            onPressed: _cancelled ? null : _cancelDownload,
            child: const Text('取消下载'),
          ),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: idle ? _check : null,
              child: const Text('检查更新'),
            ),
            if (update != null && path == null)
              FilledButton(
                onPressed: idle ? _download : null,
                child: const Text('下载 APK'),
              ),
            if (path != null)
              FilledButton(
                onPressed: idle ? _install : null,
                child: const Text('安装更新'),
              ),
            if (_showInstallSettings && path != null)
              TextButton(
                onPressed: idle ? _openInstallSettings : null,
                child: const Text('打开安装授权设置'),
              ),
          ],
        ),
      ],
    );
  }
}

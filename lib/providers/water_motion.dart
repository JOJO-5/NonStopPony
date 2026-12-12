import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Daylight is the original wallpaper. The other weights fade into it or
/// each other over local clock intervals, including across midnight.
typedef WaterLight = ({double dawn, double dusk, double night});
const daylight = (dawn: 0.0, dusk: 0.0, night: 0.0);

WaterLight waterLightAt(DateTime local) {
  final hour = local.hour + local.minute / 60;
  double fade(int start, int end) {
    final t = ((hour - start) / (end - start)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  return (
    dawn: fade(5, 6) - fade(8, 9),
    dusk: fade(16, 18) - fade(19, 21),
    night: 1 - fade(5, 6) + fade(19, 21),
  );
}

/// The page and navigation lens share one sensor subscription. Only their
/// water painters listen to individual frames.
class WaterMotion extends ChangeNotifier with WidgetsBindingObserver {
  static const preference = 'water_tilt_enabled';
  static const flowPreference = 'water_flow_enabled';
  static const lightPreference = 'water_follow_time';
  static const _channel = EventChannel('alarm_clock/water_tilt');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  WaterMotion({DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    WidgetsBinding.instance.addObserver(this);
    _active =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _load();
  }

  final DateTime Function() _clock;
  Timer? _minute;
  WaterLight _light = daylight;
  WaterLight get light => _light;
  bool _flow = false;
  bool get flow => _flow;
  bool _followTime = false;
  bool get followTime => _followTime;
  bool get animating => _allowed && _active && (_flow || _enabled);

  void _updateLight() {
    _minute?.cancel();
    final now = _clock();
    _light = _followTime ? waterLightAt(now) : daylight;
    if (!_followTime || !_active) return;
    _minute = Timer(Duration(seconds: 60 - now.second), () {
      final previous = _light;
      _updateLight();
      if (previous != _light) notifyListeners();
    });
  }

  final offset = ValueNotifier(Offset.zero);
  final seconds = ValueNotifier(0.0);
  late final Ticker _ticker = Ticker(_tick);
  double _lastTime = 0;
  double _swell = 0;
  double get swell => _swell;

  void _tick(Duration elapsed) {
    final time = elapsed.inMicroseconds / 1e6;
    final dt = time - _lastTime;
    if (dt < .032) return;
    _lastTime = time;
    // Let residual waves decay independently of the device sample rate.
    _swell *= 1 / (1 + dt * 1.55);
    seconds.value += dt;
    if (!_flow && _swell < .005) _stopTicker();
  }

  void _stopTicker() {
    _ticker.stop();
    _lastTime = 0;
    _swell = 0;
  }

  StreamSubscription<dynamic>? _subscription;
  bool _active = false;
  bool _allowed = false;
  bool _disposed = false;
  bool _enabled = false;
  bool get enabled => _enabled;
  Offset? _origin;
  Offset _velocity = Offset.zero;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (_disposed) return;
    if (!_changed.contains(preference)) {
      _enabled = supported && (prefs.getBool(preference) ?? true);
    }
    if (!_changed.contains(flowPreference)) {
      _flow = prefs.getBool(flowPreference) ?? true;
    }
    if (!_changed.contains(lightPreference)) {
      _followTime = prefs.getBool(lightPreference) ?? true;
    }
    _updateLight();
    _sync();
    notifyListeners();
  }

  final _changed = <String>{};
  Future<void> setEnabled(bool value) {
    _enabled = supported && value;
    return _save(preference, _enabled);
  }

  Future<void> setFlow(bool value) {
    _flow = value;
    return _save(flowPreference, value);
  }

  Future<void> setFollowTime(bool value) {
    _followTime = value;
    _updateLight();
    return _save(lightPreference, value);
  }

  Future<void> _save(String key, bool value) async {
    _changed.add(key);
    _sync();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  void allowMotion(bool value) {
    if (value == _allowed) return;
    _allowed = value;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    _updateLight();
    _sync();
    notifyListeners();
  }

  void _sync() {
    if (_active && _allowed && _flow) {
      if (!_ticker.isActive) _ticker.start();
    } else if (!animating || _swell == 0) {
      _stopTicker();
      seconds.value = 0;
    }
    if (supported && _enabled && _allowed && _active) {
      _subscription ??= _channel.receiveBroadcastStream().listen(
        _sample,
        onError: (Object _) => _reset(),
        onDone: _reset,
      );
    } else {
      _subscription?.cancel();
      _subscription = null;
      _reset();
    }
  }

  void _reset() {
    _swell = 0;
    _origin = null;
    _velocity = Offset.zero;
    offset.value = Offset.zero;
  }

  void _sample(dynamic data) {
    final point = Offset(data[0] as double, data[1] as double);
    if (!point.isFinite) return;
    // Calibrate at pickup. Damped spring lets the water settle after a tilt.
    final delta = point - (_origin ??= point);
    final target =
        Offset(delta.dx.clamp(-4.0, 4.0), delta.dy.clamp(-4.0, 4.0)) * 5;
    final distance = target - offset.value;
    if (distance.distance < .35 && _velocity.distance < .1) return;
    if (!_ticker.isActive) _ticker.start();
    _velocity = _velocity * .68 + distance * .11;
    _swell = (_swell + _velocity.distance * .05).clamp(0.0, 1.0);
    final next = offset.value + _velocity;
    offset.value = Offset(
      next.dx.clamp(-24.0, 24.0),
      next.dy.clamp(-24.0, 24.0),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _minute?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _subscription?.cancel();
    _ticker.dispose();
    seconds.dispose();
    offset.dispose();
    super.dispose();
  }
}

class WaterMotionScope extends StatelessWidget {
  const WaterMotionScope({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final allowed =
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.highContrastOf(context);
    return ChangeNotifierProvider(
      create: (_) => WaterMotion(),
      builder: (context, child) {
        context.read<WaterMotion>().allowMotion(allowed);
        return child!;
      },
      child: child,
    );
  }
}

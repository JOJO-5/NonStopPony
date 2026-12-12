import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The page and navigation lens share one sensor subscription. Only their
/// texture translations listen to individual samples.
class WaterMotion extends ChangeNotifier with WidgetsBindingObserver {
  static const preference = 'water_tilt_enabled';
  static const _channel = EventChannel('alarm_clock/water_tilt');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  WaterMotion() {
    WidgetsBinding.instance.addObserver(this);
    _active =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (supported) _load();
  }

  final offset = ValueNotifier(Offset.zero);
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
    if (_disposed || _changed) return;
    _enabled = prefs.getBool(preference) ?? true;
    _sync();
    notifyListeners();
  }

  bool _changed = false;
  Future<void> setEnabled(bool value) async {
    _changed = true;
    _enabled = value;
    _sync();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(preference, _enabled);
  }

  void allowMotion(bool value) {
    _allowed = value;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    _sync();
  }

  void _sync() {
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
    _velocity = _velocity * .68 + distance * .11;
    final next = offset.value + _velocity;
    offset.value = Offset(
      next.dx.clamp(-24.0, 24.0),
      next.dy.clamp(-24.0, 24.0),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _subscription?.cancel();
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

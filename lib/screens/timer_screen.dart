import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/timer_provider.dart';
import '../widgets/timer_picker.dart';
import '../widgets/timer_presets.dart';
import '../widgets/dial_interface.dart';
import 'timer_fullscreen_screen.dart';
import '../app.dart';

class TimerScreen extends StatefulWidget {
  const TimerScreen({super.key});

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> with WidgetsBindingObserver {
  Duration _pickedDuration = const Duration(minutes: 5);
  bool _hasPlayedFinishSound = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final provider = context.read<TimerProvider>();
      provider.syncFromEndTime();
    }
  }

  Future<void> _playFinishSound() async {
    if (_hasPlayedFinishSound) return;
    _hasPlayedFinishSound = true;

    HapticFeedback.heavyImpact();

    try {
      const channel = MethodChannel('com.example.alarm_clock/timer_background');
      await channel.invokeMethod('startTimerRing');
    } catch (e) {
      debugPrint('Timer ring start error: $e');
    }

    if (mounted && context.read<TimerProvider>().state == TimerState.finished) {
      final provider = context.read<TimerProvider>();
      final dismissed = await TimerFullScreenScreen.push(context);
      if (dismissed && mounted && provider.state == TimerState.finished) {
        _hasPlayedFinishSound = false;
        provider.reset();
      } else if (dismissed && mounted) {
        _hasPlayedFinishSound = false;
      }
    }
  }

  Widget _buildIdle(TimerProvider provider) {
    final minutes = _pickedDuration.inMinutes
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    final seconds = _pickedDuration.inSeconds
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    final hours = _pickedDuration.inHours.toString().padLeft(2, '0');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DialPlate(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '设定时长',
                style: TextStyle(color: kDialMark, fontWeight: FontWeight.w700),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: DialReadout('$hours:$minutes:$seconds', size: 34),
              ),
              const SizedBox(height: kSpace3),
              const Text('小时 / 分钟 / 秒', style: TextStyle(color: kDialLight)),
            ],
          ),
        ),
        const SizedBox(height: kSpace4),
        TimerPicker(
          key: ValueKey(_pickedDuration),
          initial: _pickedDuration,
          onChanged: (d) {
            setState(() => _pickedDuration = d);
            provider.setDuration(d.inSeconds);
          },
        ),
        const SizedBox(height: kSpace4),
        Semantics(
          header: true,
          child: const Text(
            '常用时长',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: kBrandTextPrimary,
            ),
          ),
        ),
        const SizedBox(height: kSpace2),
        TimerPresets(
          currentDuration: _pickedDuration,
          onSelected: (d) {
            setState(() => _pickedDuration = d);
            provider.setDuration(d.inSeconds);
          },
        ),
        const SizedBox(height: kSpace5),
        DialAction(
          label: '开始计时',
          icon: Icons.play_arrow_rounded,
          onPressed: () {
            if (provider.remainingSeconds <= 0) {
              provider.setDuration(_pickedDuration.inSeconds);
            }
            provider.start();
          },
        ),
      ],
    );
  }

  Widget _readout(String label, String time, double progress) {
    return DialPlate(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: kDialMark,
              fontWeight: FontWeight.w700,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: DialReadout(time, size: 42),
          ),
          const SizedBox(height: kSpace3),
          LinearProgressIndicator(
            value: progress,
            color: kDialMark,
            backgroundColor: const Color(0xFFD3E8EE),
            semanticsLabel: '计时进度',
          ),
        ],
      ),
    );
  }

  Widget _buildRunning(TimerProvider provider) {
    final isPaused = provider.state == TimerState.paused;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _readout(
          isPaused ? '已暂停' : '计时中',
          provider.formattedTime,
          provider.progress,
        ),
        const SizedBox(height: kSpace5),
        Wrap(
          spacing: kSpace3,
          runSpacing: kSpace3,
          children: [
            DialAction(
              label: isPaused ? '继续' : '暂停',
              icon: isPaused ? Icons.play_arrow : Icons.pause,
              onPressed: isPaused ? provider.resume : provider.pause,
            ),
            DialAction(
              label: isPaused ? '重置' : '取消',
              icon: Icons.refresh,
              onPressed: provider.reset,
              secondary: true,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFinished(TimerProvider provider) {
    _playFinishSound();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _readout('时间到!', '00:00', 1),
        const SizedBox(height: kSpace5),
        DialAction(
          label: '确定',
          icon: Icons.check,
          onPressed: () {
            _hasPlayedFinishSound = false;
            provider.reset();
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<TimerProvider>(
      builder: (context, provider, _) {
        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: kDialScreenPadding,
              children: [
                const DialHeading('倒计时'),
                const SizedBox(height: kSpace4),
                switch (provider.state) {
                  TimerState.idle => _buildIdle(provider),
                  TimerState.running => _buildRunning(provider),
                  TimerState.paused => _buildRunning(provider),
                  TimerState.finished => _buildFinished(provider),
                },
              ],
            ),
          ),
        );
      },
    );
  }
}

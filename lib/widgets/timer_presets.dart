import 'package:flutter/material.dart';
import '../app.dart';

const Color _kAccent = kBrandCopper;

class _Preset {
  final String label;
  final int seconds;
  const _Preset(this.label, this.seconds);
}

const _kPresets = [
  _Preset('1分钟', 60),
  _Preset('3分钟', 180),
  _Preset('5分钟', 300),
  _Preset('10分钟', 600),
  _Preset('15分钟', 900),
  _Preset('30分钟', 1800),
];

/// Preset duration controls that flow onto the next line.
class TimerPresets extends StatelessWidget {
  final ValueChanged<Duration> onSelected;

  const TimerPresets({super.key, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: kSpace2,
      runSpacing: kSpace2,
      children: [
        for (final preset in _kPresets)
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: _kAccent,
              minimumSize: const Size(48, 48),
            ),
            onPressed: () => onSelected(Duration(seconds: preset.seconds)),
            child: Text(preset.label),
          ),
      ],
    );
  }
}

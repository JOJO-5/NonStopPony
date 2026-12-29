import 'package:flutter/material.dart';
import '../app.dart';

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

/// Preset duration buttons with a visual match for the current readout.
class TimerPresets extends StatelessWidget {
  const TimerPresets({
    super.key,
    required this.currentDuration,
    required this.onSelected,
  });

  final Duration currentDuration;
  final ValueChanged<Duration> onSelected;

  @override
  Widget build(BuildContext context) {
    // Allow four full-width glyphs, a check mark and padding in every cell.
    // Matching a preset must not change the number of columns.
    final minWidth = MediaQuery.textScalerOf(context).scale(14) * 4 + 36;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = ((width + kSpace2) / (minWidth + kSpace2))
            .floor()
            .clamp(1, 3);
        final buttonWidth = (width - kSpace2 * (columns - 1)) / columns;
        return Wrap(
          spacing: kSpace2,
          runSpacing: kSpace2,
          children: [
            for (final preset in _kPresets)
              SizedBox(
                width: buttonWidth,
                child: _buildPreset(context, preset),
              ),
          ],
        );
      },
    );
  }

  Widget _buildPreset(BuildContext context, _Preset preset) {
    final duration = Duration(seconds: preset.seconds);
    final matches = currentDuration == duration;
    final highContrast = MediaQuery.highContrastOf(context);
    final ink = highContrast ? kBrandTextPrimary : kBrandCopperDeep;
    final surface = highContrast ? kBrandSurface : const Color(0x80FFFFFF);

    return MergeSemantics(
      child: Semantics(
        selected: matches,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: ink,
            backgroundColor: matches ? const Color(0xFFC6EEE4) : surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            side: highContrast
                ? BorderSide(color: ink, width: matches ? 2 : 1)
                : BorderSide.none,
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.all(kSpace2),
            animationDuration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : null,
          ),
          onPressed: () => onSelected(duration),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (matches) ...[
                Icon(Icons.check_rounded, size: 16, color: ink),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  preset.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: matches ? FontWeight.w700 : FontWeight.w600,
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

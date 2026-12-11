import 'package:flutter/material.dart';

import 'glass_refraction.dart';

/// The selected tab refracts a dedicated decorative surface. The dock labels
/// and anything else on screen are outside the filter's input.
class GlassSelection extends StatelessWidget {
  const GlassSelection({super.key, this.flow = 0});

  final double flow;

  @override
  Widget build(BuildContext context) {
    final contrast = MediaQuery.highContrastOf(context);
    final radius = BorderRadius.circular(20);
    final glow = flow.abs();
    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: contrast || glow == 0
              ? null
              : RadialGradient(
                  center: Alignment(0.92 * flow.sign, -0.8),
                  radius: 0.58,
                  colors: [
                    Colors.white.withValues(alpha: 0.82 * glow),
                    const Color(0xFFECFDFF).withValues(alpha: 0.40 * glow),
                    const Color(0x00ECFDFF),
                  ],
                  stops: const [0, 0.34, 1],
                ),
          border: Border.all(
            color: contrast ? const Color(0xFF226D79) : const Color(0xD9FFFFFF),
          ),
        ),
        child: contrast
            ? const ColoredBox(color: Color(0xFFDCEFF3))
            : const GlassRefraction(
                blurFallback: true,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xB4FFFFFF),
                        Color(0x80CAEAF2),
                        Color(0x6436A8B8),
                      ],
                      stops: [0, 0.45, 1],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

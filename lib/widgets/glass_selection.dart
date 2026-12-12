import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// The optical lens sits between the shared decorative crop and the labels.
class GlassSelection extends StatelessWidget {
  const GlassSelection({super.key, this.flow = 0});

  final double flow;

  @override
  Widget build(BuildContext context) {
    final contrast = MediaQuery.highContrastOf(context);
    if (contrast || !ui.ImageFilter.isShaderFilterSupported) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFFE4F4FF),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: contrast ? const Color(0xFF226D79) : const Color(0xF2FFFFFF),
          ),
        ),
      );
    }

    final travel = flow.abs();
    return GlassContainer(
      quality: GlassQuality.premium,
      useOwnLayer: true,
      shape: const LiquidRoundedSuperellipse(borderRadius: 28),
      settings: LiquidGlassSettings(
        bodyMode: GlassBodyMode.clear,
        glassColor: const Color(
          0xFFE9F6FF,
        ).withValues(alpha: 0.58 - travel * 0.27),
        thickness: 16 + travel * 6,
        blur: 0,
        lightAngle: 2.35 + flow * 0.5,
        lightIntensity: 0.78 + travel * 0.16,
        refractiveIndex: 1.23,
        chromaticAberration: 0.01,
        edgeAbsorption: 0.12,
        shadowElevation: 0.4,
      ),
      child: const SizedBox.expand(),
    );
  }
}

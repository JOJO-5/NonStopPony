import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';

import '../providers/water_motion.dart';
import '../app.dart';

/// Use translucent surfaces only over the shared light wallpaper.
bool usesFrostedContentSurface(BuildContext context) =>
    !MediaQuery.highContrastOf(context) &&
    context.watch<WaterMotion?>() != null;

/// A single translucent gradient that lets a quiet amount of the backdrop
/// read through text-heavy cards without adding another filter pass.
BoxDecoration contentSurfaceDecoration(
  BuildContext context, {
  required double radius,
  required double borderWidth,
  Color fallbackBorder = kBrandOutlineVariant,
}) {
  final frosted = usesFrostedContentSurface(context);
  return BoxDecoration(
    color: frosted ? null : kBrandSurface,
    gradient: frosted
        ? const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xEBFFFFFF),
              Color(0x73FFFFFF),
              Color(0x44F1F9FF),
              Color(0x5BD1E8FF),
              Color(0xB8FFFFFF),
            ],
            stops: [0, .08, .47, .92, 1],
          )
        : null,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: frosted ? const Color(0xEDFFFFFF) : fallbackBorder,
      width: borderWidth,
    ),
    boxShadow: frosted
        ? const [
            BoxShadow(
              color: Color(0x17163658),
              blurRadius: 15,
              spreadRadius: -3,
              offset: Offset(0, 4),
            ),
          ]
        : null,
  );
}

/// Shared mint tint for the alarm and timer selection bands.
const kWheelMint = Color(0xFF9DE4DA);

/// Reserve live refraction for the main readout, not every scrolling row.
class GlassPanel extends StatelessWidget {
  const GlassPanel({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!usesFrostedContentSurface(context) ||
        !ui.ImageFilter.isShaderFilterSupported) {
      return DecoratedBox(
        decoration: contentSurfaceDecoration(
          context,
          radius: kRadiusLg,
          borderWidth: 1,
        ),
        child: child,
      );
    }
    return GlassContainer(
      quality: GlassQuality.premium,
      useOwnLayer: true,
      shape: const LiquidRoundedSuperellipse(borderRadius: kRadiusLg),
      settings: const LiquidGlassSettings(
        bodyMode: GlassBodyMode.clear,
        glassColor: Color(0x42FFFFFF),
        thickness: 14,
        blur: 1,
        refractiveIndex: 1.2,
        lightIntensity: .72,
        shadowElevation: .5,
      ),
      child: child,
    );
  }
}

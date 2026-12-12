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

double moonlightOf(BuildContext context) => MediaQuery.highContrastOf(context)
    ? 0
    : context.watch<WaterMotion?>()?.light.night ?? 0;
Color waterCaptionColor(BuildContext context) => Color.lerp(
  kBrandTextSecondary,
  const Color(0xFF102840),
  moonlightOf(context),
)!;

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
        ? LinearGradient.lerp(
            const LinearGradient(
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
            ),
            const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xF0FFFFFF),
                Color(0xA8EDF7FF),
                Color(0x8BD9EDFF),
                Color(0xCCFFFFFF),
              ],
              stops: [0, .12, .85, 1],
            ),
            moonlightOf(context),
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

/// Android stretch isolates the list in an ImageFiltered layer. A glass
/// readout inside that layer can no longer sample the wallpaper behind it.
class GlassScrollRegion extends StatelessWidget {
  const GlassScrollRegion({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    if (behavior.getPlatform(context) != TargetPlatform.android) return child;
    return ScrollConfiguration(
      behavior: behavior.copyWith(overscroll: false),
      child: child,
    );
  }
}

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
      settings: LiquidGlassSettings(
        bodyMode: GlassBodyMode.clear,
        glassColor: Color.lerp(
          const Color(0x42FFFFFF),
          const Color(0x97EAF6FF),
          moonlightOf(context),
        )!,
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

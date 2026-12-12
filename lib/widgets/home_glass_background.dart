import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';

import '../providers/water_motion.dart';
import '../app.dart';

/// Standalone routes need their own backdrop above the previous route.
class WaterScaffold extends StatelessWidget {
  const WaterScaffold({super.key, this.appBar, required this.body});
  final PreferredSizeWidget? appBar;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final contrast = MediaQuery.highContrastOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (!contrast) const HomeGlassBackground(),
        Scaffold(
          backgroundColor: contrast ? kBrandWarmBg : Colors.transparent,
          appBar: appBar,
          body: body,
        ),
      ],
    );
  }
}

/// A single motion-aware backdrop shared by every tab in the main shell.
class HomeGlassBackground extends StatelessWidget {
  const HomeGlassBackground({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const AmbientGlassTexture(),
          // Place the rim outside the viewport. Only the refracted shoulder
          // reaches the screen, leaving the centre clear behind the text.
          if (ui.ImageFilter.isShaderFilterSupported)
            const Positioned.fill(
              left: -8,
              right: -8,
              top: -8,
              bottom: -8,
              child: GlassContainer(
                quality: GlassQuality.premium,
                useOwnLayer: true,
                shape: LiquidRoundedSuperellipse(borderRadius: 24),
                settings: LiquidGlassSettings(
                  bodyMode: GlassBodyMode.clear,
                  glassColor: Color(0x00FFFFFF),
                  thickness: 24,
                  blur: 0,
                  saturation: 1,
                  refractiveIndex: 1.19,
                  chromaticAberration: 0,
                  shadowElevation: 0,
                  lightIntensity: 0.16,
                  edgeAbsorption: 0.04,
                ),
                child: SizedBox.expand(),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Paint an opaque, viewport-aligned crop behind the dock so the lens never
/// samples scrolling text, the confirmation snackbar or its own labels.
class AmbientGlassTexture extends StatelessWidget {
  const AmbientGlassTexture({
    super.key,
    this.viewport,
    this.left = 0,
    this.bottom = 0,
  });

  final Size? viewport;
  final double left;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final motion = context.watch<WaterMotion?>();
    final fallback = CustomPaint(
      painter: _AmbientGlassPainter(viewport, left, bottom),
    );
    if (motion == null || MediaQuery.highContrastOf(context)) return fallback;
    return LayoutBuilder(
      builder: (_, constraints) {
        final world = viewport ?? constraints.biggest;
        // Both crops use the same oversized image and the same translation.
        const inset = 26.0;
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: [
            fallback,
            Positioned(
              left: -left - inset,
              bottom: -bottom - inset,
              width: world.width + 2 * inset,
              height: world.height + 2 * inset,
              child: ValueListenableBuilder<Offset>(
                valueListenable: motion.offset,
                builder: (_, shift, image) =>
                    Transform.translate(offset: shift, child: image),
                child: Image.asset(
                  'assets/water_light.png',
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AmbientGlassPainter extends CustomPainter {
  const _AmbientGlassPainter(this.viewport, this.left, this.bottom);

  final Size? viewport;
  final double left;
  final double bottom;

  // Broad sources outside the viewport leave a calm, neutral reading area.
  static const _light = [
    LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFF9FCFF), Color(0xFFEDF5F8), Color(0xFFE1EFF4)],
      stops: [0, .52, 1],
    ),
    RadialGradient(
      center: Alignment(1.12, -.86),
      radius: 1.05,
      colors: [Color(0xB8A9D5F8), Color(0x00A9D5F8)],
    ),
    RadialGradient(
      center: Alignment(-1.16, .52),
      radius: 1.18,
      colors: [Color(0xB59BE3D6), Color(0x009BE3D6)],
    ),
    RadialGradient(
      center: Alignment(1.08, 1.08),
      radius: .94,
      colors: [Color(0x91B1C9F2), Color(0x00B1C9F2)],
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final world = viewport ?? size;
    final origin = Offset(left, world.height - bottom - size.height);
    final bounds = -origin & world;
    final paint = Paint();
    for (final light in _light) {
      canvas.drawRect(
        Offset.zero & size,
        paint..shader = light.createShader(bounds),
      );
    }
  }

  @override
  bool shouldRepaint(_AmbientGlassPainter old) =>
      viewport != old.viewport || left != old.left || bottom != old.bottom;
}

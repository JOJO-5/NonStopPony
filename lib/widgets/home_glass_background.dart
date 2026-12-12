import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// A single stationary backdrop shared by every tab in the main shell.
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
  Widget build(BuildContext context) =>
      CustomPaint(painter: _AmbientGlassPainter(viewport, left, bottom));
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
      colors: [Color(0xADBDDFF7), Color(0x00BDDFF7)],
    ),
    RadialGradient(
      center: Alignment(-1.16, .52),
      radius: 1.18,
      colors: [Color(0xB5AFE7D9), Color(0x00AFE7D9)],
    ),
    RadialGradient(
      center: Alignment(1.08, 1.08),
      radius: .94,
      colors: [Color(0x80BCCFF1), Color(0x00BCCFF1)],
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

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// A single stationary backdrop shared by every tab in the main shell.
class HomeGlassBackground extends StatelessWidget {
  const HomeGlassBackground({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          return Stack(
            fit: StackFit.expand,
            children: [
              const AmbientGlassTexture(),
              if (ui.ImageFilter.isShaderFilterSupported)
                Positioned(
                  left: -width * 0.37,
                  right: -width * 0.12,
                  top: -height * 0.24,
                  bottom: -height * 0.34,
                  child: const GlassContainer(
                    quality: GlassQuality.standard,
                    useOwnLayer: true,
                    shape: LiquidOval(),
                    settings: LiquidGlassSettings(
                      bodyMode: GlassBodyMode.clear,
                      glassColor: Color(0x00FFFFFF),
                      thickness: 22,
                      blur: 0,
                      saturation: 1,
                      refractiveIndex: 1.15,
                      chromaticAberration: 0,
                      shadowElevation: 0,
                      lightIntensity: 0.31,
                      edgeAbsorption: 0.06,
                    ),
                    child: SizedBox.expand(),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

/// Draws the same opaque decorative texture for the page or a cropped region.
/// The dock paints its crop before any glass, so a live backdrop read never
/// samples the page's text, notifications, or the dock's own labels.
class AmbientGlassTexture extends StatefulWidget {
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
  State<AmbientGlassTexture> createState() => _AmbientGlassTextureState();
}

class _AmbientGlassTextureState extends State<AmbientGlassTexture> {
  static final _program = ui.FragmentProgram.fromAsset(
    'shaders/ambient_glass.frag',
  );
  ui.FragmentShader? _shader;

  @override
  Widget build(BuildContext context) => FutureBuilder<ui.FragmentProgram>(
    future: ui.ImageFilter.isShaderFilterSupported ? _program : null,
    builder: (context, snapshot) {
      final program = snapshot.data;
      if (program != null) _shader ??= program.fragmentShader();
      return CustomPaint(
        painter: _AmbientGlassPainter(
          shader: _shader,
          viewport: widget.viewport,
          left: widget.left,
          bottom: widget.bottom,
        ),
      );
    },
  );

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }
}

class _AmbientGlassPainter extends CustomPainter {
  const _AmbientGlassPainter({
    required this.shader,
    required this.viewport,
    required this.left,
    required this.bottom,
  });

  final ui.FragmentShader? shader;
  final Size? viewport;
  final double left;
  final double bottom;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final world = viewport ?? size;
    final origin = Offset(left, world.height - bottom - size.height);
    final shader = this.shader;
    final Paint paint;
    if (shader != null) {
      shader
        ..setFloat(0, world.width)
        ..setFloat(1, world.height)
        ..setFloat(2, origin.dx)
        ..setFloat(3, origin.dy);
      paint = Paint()..shader = shader;
    } else {
      final bounds = -origin & world;
      paint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFBFEFF), Color(0xFFF1F8FC), Color(0xFFD7EFED)],
          stops: [0, 0.47, 1],
        ).createShader(bounds);
    }
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(_AmbientGlassPainter old) =>
      shader != old.shader ||
      viewport != old.viewport ||
      left != old.left ||
      bottom != old.bottom;
}

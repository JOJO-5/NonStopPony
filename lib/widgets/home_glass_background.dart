import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The alarm tab's decorative backdrop. The shader generates its own texture,
/// so the foreground widgets are never inputs to the refraction.
class HomeGlassBackground extends StatelessWidget {
  const HomeGlassBackground({super.key});

  static final _program = ui.FragmentProgram.fromAsset(
    'shaders/home_glass.frag',
  );

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFBFEFF), Color(0xFFF5FBFC), Color(0xFFEAF6F7)],
        stops: [0, 0.54, 1],
      ),
    ),
    child: Align(
      alignment: Alignment.bottomCenter,
      child: FractionallySizedBox(
        widthFactor: 1,
        heightFactor: 0.49,
        child: FutureBuilder<ui.FragmentProgram>(
          future: _program,
          builder: (context, snapshot) {
            final program = snapshot.data;
            return program == null
                ? const SizedBox.expand()
                : RepaintBoundary(child: _GlassSurface(program: program));
          },
        ),
      ),
    ),
  );
}

class _GlassSurface extends StatefulWidget {
  const _GlassSurface({required this.program});

  final ui.FragmentProgram program;

  @override
  State<_GlassSurface> createState() => _GlassSurfaceState();
}

class _GlassSurfaceState extends State<_GlassSurface> {
  late final ui.FragmentShader _shader;

  @override
  void initState() {
    super.initState();
    _shader = widget.program.fragmentShader();
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _GlassPainter(_shader));

  @override
  void dispose() {
    _shader.dispose();
    super.dispose();
  }
}

class _GlassPainter extends CustomPainter {
  const _GlassPainter(this.shader);

  final ui.FragmentShader shader;

  // The capture build changes the sampling coordinates only. Its color,
  // silhouette, shadows and rim match the regular build.
  static const _disableRefraction = bool.fromEnvironment(
    'NSP_DISABLE_HOME_REFRACTION',
  );

  @override
  void paint(Canvas canvas, Size size) {
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, _disableRefraction ? 0 : 1);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_GlassPainter oldDelegate) => shader != oldDelegate.shader;
}

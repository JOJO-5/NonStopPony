import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import 'glass_refraction.dart';

/// A static ice field with small, independently sampled decorative lenses.
class IceBackground extends StatefulWidget {
  const IceBackground({super.key, required this.pulses});

  final ValueListenable<int> pulses;

  @override
  State<IceBackground> createState() => _IceBackgroundState();
}

class _IceBackgroundState extends State<IceBackground>
    with SingleTickerProviderStateMixin {
  late final _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 660),
    value: 1,
  );
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    widget.pulses.addListener(_play);
  }

  @override
  void didUpdateWidget(covariant IceBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulses != oldWidget.pulses) {
      oldWidget.pulses.removeListener(_play);
      widget.pulses.addListener(_play);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion && _shimmer.isAnimating) _shimmer.value = 1;
  }

  void _play() {
    if (!_reduceMotion) _shimmer.forward(from: 0);
  }

  @override
  void dispose() {
    widget.pulses.removeListener(_play);
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final lenses = [
          Rect.fromLTWH(
            size.width * 0.59,
            size.height * 0.028,
            size.width * 0.56,
            size.height * 0.26,
          ),
          Rect.fromLTWH(
            size.width * 0.47,
            size.height * 0.61,
            size.width * 0.66,
            size.height * 0.33,
          ),
        ];
        return Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(child: CustomPaint(painter: _IcePainter(size))),
            for (final lens in lenses)
              Positioned.fromRect(
                rect: lens,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      child: ClipRect(
                        child: GlassRefraction(
                          shaderAsset: 'shaders/ice_rim.frag',
                          child: CustomPaint(
                            painter: _IcePainter(size, lens.topLeft),
                          ),
                        ),
                      ),
                    ),
                    if (!_reduceMotion)
                      RepaintBoundary(
                        child: CustomPaint(painter: _ShimmerPainter(_shimmer)),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _ShimmerPainter extends CustomPainter {
  _ShimmerPainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t == 0 || t == 1) return;
    final oval = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.width * 0.96,
      height: size.height * 0.96,
    );
    final start = math.pi * (0.68 + 0.79 * Curves.easeInOut.transform(t));
    const sweep = 0.90;
    final alpha = math.sin(math.pi * t);
    final midpoint = start + sweep / 2;
    final hotspot = Alignment(math.cos(midpoint), math.sin(midpoint));
    for (final (width, color, strength) in [
      (8.0, const Color(0xFF82CAD7), 0.37),
      (3.4, Colors.white, 0.94),
    ]) {
      canvas.drawArc(
        oval,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width
          ..shader = RadialGradient(
            center: hotspot,
            radius: 0.24,
            colors: [
              color.withValues(alpha: strength * alpha),
              color.withValues(alpha: 0),
            ],
          ).createShader(oval),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ShimmerPainter oldDelegate) =>
      progress != oldDelegate.progress;
}

class _IcePainter extends CustomPainter {
  const _IcePainter(this.field, [this.origin = Offset.zero]);

  final Size field;
  final Offset origin;

  @override
  void paint(Canvas canvas, Size size) {
    final w = field.width;
    final h = field.height;
    final bounds = Offset.zero & field;
    canvas.save();
    canvas.translate(-origin.dx, -origin.dy);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFBFEFF), Color(0xFFF7FCFD), Color(0xFFF0F8FA)],
          stops: [0, 0.54, 1],
        ).createShader(bounds),
    );
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0.95, -0.88),
          radius: 0.65,
          colors: [Color(0x3375D4D9), Color(0x0075D4D9)],
        ).createShader(bounds),
    );
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0.78, 0.74),
          radius: 0.65,
          colors: [Color(0x377CCED5), Color(0x007CCED5)],
        ).createShader(bounds),
    );

    final upperBand = Path()
      ..moveTo(0.42 * w, 0.17 * h)
      ..cubicTo(0.63 * w, 0.08 * h, 0.88 * w, 0.21 * h, 1.10 * w, 0.09 * h);
    canvas.drawPath(
      upperBand,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..shader = const LinearGradient(
          colors: [Color(0x0069C9D1), Color(0x4574CDD4), Color(0x9FFFFFFF)],
          stops: [0.35, 0.73, 1],
        ).createShader(bounds),
    );

    // Low-contrast light bands cross the lens rather than ending at its edge.
    for (final (offset, width, color) in [
      (0.0, 2.3, const Color(0x5272C4CE)),
      (5.0, 1.3, const Color(0xD8FFFFFF)),
    ]) {
      final curve = Path()
        ..moveTo(-0.08 * w, 0.89 * h + offset)
        ..cubicTo(
          0.30 * w,
          0.64 * h + offset,
          0.63 * w,
          0.9 * h + offset,
          1.09 * w,
          0.67 * h + offset,
        );
      canvas.drawPath(
        curve,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..shader = LinearGradient(
            colors: [color.withValues(alpha: 0), color, color],
            stops: const [0, 0.36, 1],
          ).createShader(bounds),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IcePainter oldDelegate) =>
      field != oldDelegate.field || origin != oldDelegate.origin;
}

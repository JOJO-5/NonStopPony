import 'package:flutter/material.dart';

import 'glass_refraction.dart';

/// The tab surfaces share this static artwork. The small lens only sees a
/// second copy of the artwork painted in its local viewport.
class IceBackground extends StatelessWidget {
  const IceBackground({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final origin = Offset(size.width * 0.56, size.height * 0.62);
          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: _IcePainter(size)),
              Positioned(
                left: origin.dx,
                top: origin.dy,
                width: size.width * 0.48,
                height: size.height * 0.28,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(70),
                  child: Opacity(
                    opacity: 0.7,
                    child: GlassRefraction(
                      child: CustomPaint(painter: _IcePainter(size, origin)),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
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

    // Low-contrast light bands cross the lens rather than ending at its edge.
    for (final (offset, width, color) in [
      (0.0, 2.3, const Color(0x3F72C4CE)),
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

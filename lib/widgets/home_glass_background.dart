import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// The experimental glass panel sees only the decoration painted before it.
class HomeGlassBackground extends StatelessWidget {
  const HomeGlassBackground({super.key});

  static const _showGlass = bool.fromEnvironment(
    'NSP_NATIVE_HOME_GLASS',
    defaultValue: true,
  );

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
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
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              return Stack(
                fit: StackFit.expand,
                children: [
                  const RepaintBoundary(
                    child: CustomPaint(painter: _IceRibbonPainter()),
                  ),
                  if (_showGlass && ui.ImageFilter.isShaderFilterSupported)
                    Positioned(
                      top: size.height * 0.17,
                      bottom: size.height * 0.16,
                      left: size.width * 0.045,
                      right: size.width * 0.055,
                      child: const GlassContainer(
                        quality: GlassQuality.premium,
                        useOwnLayer: true,
                        shape: LiquidVerticalRoundedSuperellipse(
                          topRadius: 55,
                          bottomRadius: 108,
                        ),
                        settings: LiquidGlassSettings(
                          glassColor: Color(0x08F4FFFF),
                          thickness: 32,
                          blur: 0,
                          chromaticAberration: 0.016,
                          lightIntensity: 0.85,
                          ambientStrength: 0.14,
                          refractiveIndex: 1.24,
                          saturation: 1.06,
                          edgeAbsorption: 0.16,
                          rimLight: 0.3,
                          lensModel: GlassLensModel.paraxial,
                          bodyMode: GlassBodyMode.clear,
                        ),
                        child: SizedBox.expand(),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _IceRibbonPainter extends CustomPainter {
  const _IceRibbonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0.56, 0.04),
          radius: 0.82,
          colors: [Color(0x6279CFC7), Color(0x0079CFC7)],
        ).createShader(bounds),
    );
    for (final (offset, width, colors) in [
      (5.0, 19.0, const [Color(0x8D7AC5D4), Color(0x9076C9B6)]),
      (-3.0, 2.0, const [Color(0xECF9FEFF), Color(0xF1F7FFFC)]),
    ]) {
      final ribbon = Path()
        ..moveTo(-0.06 * w, 0.70 * h + offset)
        ..cubicTo(
          0.31 * w,
          0.86 * h + offset,
          0.59 * w,
          0.25 * h + offset,
          1.06 * w,
          0.37 * h + offset,
        );
      canvas.drawPath(
        ribbon,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..shader = LinearGradient(colors: colors).createShader(bounds),
      );
    }
  }

  @override
  bool shouldRepaint(_IceRibbonPainter oldDelegate) => false;
}

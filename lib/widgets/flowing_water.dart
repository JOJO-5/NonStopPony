import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../providers/water_motion.dart';

/// Each crop owns its shader uniforms. Flutter's image cache shares the
/// decoded wallpaper, and both shaders read the same clock and sensor data.
class FlowingWater extends StatefulWidget {
  const FlowingWater({super.key, required this.motion});
  final WaterMotion motion;

  @override
  State<FlowingWater> createState() => _FlowingWaterState();
}

class _FlowingWaterState extends State<FlowingWater> {
  static const _wallpaper = AssetImage('assets/water_light.png');
  static final _program = ui.FragmentProgram.fromAsset(
    'shaders/water_flow.frag',
  );
  ui.FragmentShader? _shader;
  ImageInfo? _frame;
  late final ImageStream _stream;
  late final _listener = ImageStreamListener(_onFrame, onError: (_, _) {});

  @override
  void initState() {
    super.initState();
    _stream = _wallpaper.resolve(ImageConfiguration.empty)
      ..addListener(_listener);
    _loadShader();
  }

  Future<void> _loadShader() async {
    try {
      final program = await _program;
      if (mounted) setState(() => _shader = program.fragmentShader());
    } catch (error) {
      debugPrint('Using static water background: $error');
    }
  }

  void _onFrame(ImageInfo info, bool synchronous) {
    _frame?.dispose();
    _frame = info;
    if (!synchronous) setState(() {});
  }

  @override
  void dispose() {
    _stream.removeListener(_listener);
    _frame?.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    final image = _frame?.image;
    if (image == null) return const SizedBox.shrink();
    final animate =
        !MediaQuery.disableAnimationsOf(context) && widget.motion.animating;
    if (shader == null || (!animate && widget.motion.light == daylight)) {
      return RawImage(image: image, fit: BoxFit.cover);
    }
    return CustomPaint(
      painter: _WaterPainter(shader, image, widget.motion, animate),
    );
  }
}

class _WaterPainter extends CustomPainter {
  _WaterPainter(this.shader, this.image, this.motion, bool animate)
    : light = motion.light,
      flowing = motion.flow && animate,
      tiltEnabled = motion.enabled && animate,
      super(repaint: motion.seconds);

  final ui.FragmentShader shader;
  final ui.Image image;
  final WaterMotion motion;
  final WaterLight light;
  final bool flowing;
  final bool tiltEnabled;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final tilt = motion.offset.value / 24;
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, image.width.toDouble())
      ..setFloat(3, image.height.toDouble())
      ..setFloat(4, motion.seconds.value)
      ..setFloat(5, tilt.dx)
      ..setFloat(6, tilt.dy)
      ..setFloat(7, motion.swell)
      ..setFloat(8, flowing ? 1 : 0)
      ..setFloat(9, light.dawn)
      ..setFloat(10, light.dusk)
      ..setFloat(11, light.night)
      ..setImageSampler(0, image);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_WaterPainter old) =>
      shader != old.shader ||
      image != old.image ||
      motion != old.motion ||
      light != old.light ||
      flowing != old.flowing ||
      tiltEnabled != old.tiltEnabled;
}

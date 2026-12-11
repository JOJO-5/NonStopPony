import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Applies the glass lens only to the decoration supplied as [child].
class GlassRefraction extends StatefulWidget {
  const GlassRefraction({
    super.key,
    required this.child,
    this.blurFallback = false,
  });

  final Widget child;
  final bool blurFallback;

  @override
  State<GlassRefraction> createState() => _GlassRefractionState();
}

class _GlassRefractionState extends State<GlassRefraction> {
  static Future<ui.FragmentProgram>? _program;
  ui.FragmentShader? _shader;
  ui.ImageFilter? _refraction;

  @override
  void initState() {
    super.initState();
    if (ui.ImageFilter.isShaderFilterSupported) _loadShader();
  }

  Future<void> _loadShader() async {
    ui.FragmentShader? candidate;
    try {
      final program = await (_program ??= ui.FragmentProgram.fromAsset(
        'shaders/glass_lens.frag',
      ));
      if (!mounted) return;
      candidate = program.fragmentShader();
      final filter = ui.ImageFilter.shader(candidate);
      setState(() {
        _shader = candidate;
        _refraction = filter;
      });
    } catch (_) {
      candidate?.dispose();
      // A decorative surface remains visible when the shader is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    final refraction = _refraction;
    if (refraction != null) {
      return ImageFiltered(imageFilter: refraction, child: widget.child);
    }
    if (widget.blurFallback) {
      return ImageFiltered(
        imageFilter: ui.ImageFilter.blur(
          sigmaX: 3,
          sigmaY: 3,
          tileMode: ui.TileMode.clamp,
        ),
        child: widget.child,
      );
    }
    return widget.child;
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }
}

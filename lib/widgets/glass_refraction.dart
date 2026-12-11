import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Applies the glass lens only to the decoration supplied as [child].
class GlassRefraction extends StatefulWidget {
  const GlassRefraction({
    super.key,
    required this.child,
    this.blurFallback = false,
    this.shaderAsset = 'shaders/glass_lens.frag',
  });

  final Widget child;
  final bool blurFallback;
  final String shaderAsset;

  @override
  State<GlassRefraction> createState() => _GlassRefractionState();
}

class _GlassRefractionState extends State<GlassRefraction> {
  static final _programs = <String, Future<ui.FragmentProgram>>{};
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
      final asset = widget.shaderAsset;
      final program = await _programs.putIfAbsent(
        asset,
        () => ui.FragmentProgram.fromAsset(asset),
      );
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

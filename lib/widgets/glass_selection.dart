import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The selected tab refracts a dedicated decorative surface. The dock labels
/// and anything else on screen are outside the filter's input.
class GlassSelection extends StatefulWidget {
  const GlassSelection({super.key});

  @override
  State<GlassSelection> createState() => _GlassSelectionState();
}

class _GlassSelectionState extends State<GlassSelection> {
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
      // The fallback is an ordinary frost filter, not a shader.
    }
  }

  @override
  Widget build(BuildContext context) {
    final contrast = MediaQuery.highContrastOf(context);
    final radius = BorderRadius.circular(20);
    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: contrast ? const Color(0xFF226D79) : const Color(0xD9FFFFFF),
          ),
        ),
        child: contrast
            ? const ColoredBox(color: Color(0xFFDCEFF3))
            : ImageFiltered(
                imageFilter:
                    _refraction ??
                    ui.ImageFilter.blur(
                      sigmaX: 3,
                      sigmaY: 3,
                      tileMode: ui.TileMode.clamp,
                    ),
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xB4FFFFFF),
                        Color(0x80CAEAF2),
                        Color(0x6436A8B8),
                      ],
                      stops: [0, 0.45, 1],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }
}

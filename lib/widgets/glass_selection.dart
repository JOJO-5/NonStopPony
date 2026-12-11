import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Refraction is restricted to the selected tab. Text and icons are painted
/// separately so their outlines never pass through the filter.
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
      final program = await (_program ??=
          ui.FragmentProgram.fromAsset('shaders/glass_lens.frag'));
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
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: contrast ? const Color(0xFFDCEFF3) : null,
        gradient: contrast
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0x8CFFFFFF), Color(0x4936A8B8)],
              ),
        borderRadius: radius,
        border: Border.all(
          color: contrast ? const Color(0xFF226D79) : const Color(0xD9FFFFFF),
        ),
      ),
    );
    return ClipRRect(
      borderRadius: radius,
      child: contrast
          ? surface
          : BackdropFilter(
              filter: _refraction ?? ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
              child: surface,
            ),
    );
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }
}

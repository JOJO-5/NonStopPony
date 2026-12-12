import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app.dart';

/// Matches the main shell's renderer and high-contrast fallbacks.
bool usesFrostedContentSurface(BuildContext context) =>
    !MediaQuery.highContrastOf(context) &&
    ui.ImageFilter.isShaderFilterSupported;

/// A single translucent gradient that lets a quiet amount of the backdrop
/// read through text-heavy cards without adding another filter pass.
BoxDecoration contentSurfaceDecoration(
  BuildContext context, {
  required double radius,
  required double borderWidth,
  Color fallbackBorder = kBrandOutlineVariant,
}) {
  final frosted = usesFrostedContentSurface(context);
  return BoxDecoration(
    color: frosted ? null : kBrandSurface,
    gradient: frosted
        ? const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xE6F7FFFF), Color(0xC9EEF9FC), Color(0xC2E0F3EF)],
            stops: [0, 0.17, 1],
          )
        : null,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: frosted ? const Color(0xA8F5FFFF) : fallbackBorder,
      width: borderWidth,
    ),
  );
}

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
            colors: [Color(0xFAFFFFFF), Color(0xCCFFFFFF), Color(0x80F1FCFF)],
            stops: [0, 0.46, 1],
          )
        : null,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: frosted ? const Color(0xEDFFFFFF) : fallbackBorder,
      width: borderWidth,
    ),
    boxShadow: frosted
        ? const [
            BoxShadow(
              color: Color(0x14205066),
              blurRadius: 18,
              spreadRadius: -3,
              offset: Offset(0, 4),
            ),
          ]
        : null,
  );
}

/// Shared mint tint for the alarm and timer selection bands.
const kWheelMint = Color(0xFF9DE4DA);

import 'package:flutter/material.dart';

import '../app.dart';
import 'content_surface.dart';

/// The transparent center lets the live water show through the teal tint.
class GlassAction extends StatelessWidget {
  const GlassAction({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final solid = MediaQuery.highContrastOf(context);
    return FilledButton(
      onPressed: onPressed,
      style:
          FilledButton.styleFrom(
            backgroundColor: solid ? kBrandCopperAction : Colors.transparent,
            foregroundColor: Colors.white,
            disabledBackgroundColor: kBrandTextSecondary,
            disabledForegroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            minimumSize: const Size(48, 52),
            animationDuration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 140),
          ).copyWith(
            backgroundBuilder: (context, states, child) {
              if (solid || states.contains(WidgetState.disabled)) return child!;
              return DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF97E7E3),
                      Color(0xE6128588),
                      Color(0xDE005561),
                      Color(0xDD004550),
                      Color(0xE3096770),
                      Color(0xFF003C46),
                    ],
                    stops: [0, .035, .17, .78, .95, 1],
                  ),
                  border: Border.all(color: const Color(0x8CFFFFFF), width: .7),
                ),
                child: child,
              );
            },
          ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        children: [
          if (icon != null) Icon(icon, size: 22),
          Text(
            label,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

const wheelZoom = 1.26;
double wheelExtent(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(28) * 1.2 + 16;

class TimeLens extends StatelessWidget {
  const TimeLens({super.key, required this.child, this.compact = false});
  final Widget child;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final high = MediaQuery.highContrastOf(context);
    final extent = wheelExtent(context);
    return SizedBox(
      height: extent * (compact || extent > 62 ? 3.2 : 5),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 4,
            right: 4,
            height: extent * wheelZoom,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(80),
                color: high ? kWheelMint : null,
                gradient: high
                    ? null
                    : const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xF5FFFFFF),
                          Color(0xADA1E3DE),
                          Color(0x7393DAD2),
                          Color(0xB8C8F8EF),
                          Color(0xEBFFFFFF),
                        ],
                        stops: [0, .075, .52, .95, 1],
                      ),
                border: Border.all(
                  color: high ? kBrandCopperDeep : const Color(0xBCFFFFFF),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: high
                ? child
                : ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (bounds) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black,
                        Colors.black,
                        Colors.transparent,
                      ],
                      stops: [0, .36, .64, 1],
                    ).createShader(bounds),
                    child: child,
                  ),
          ),
        ],
      ),
    );
  }
}

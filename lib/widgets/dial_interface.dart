import 'package:flutter/material.dart';

import '../app.dart';

const kDialFace = Color(0xFFF5FCFF);
const kDialLight = Color(0xFF132D38);
const kDialMark = Color(0xFF166472);
const kDialScreenPadding = EdgeInsets.fromLTRB(
  kSpace5, kSpace3, kSpace5, kSpace6,
);

class DialHeading extends StatelessWidget {
  const DialHeading(this.title, {super.key, this.detail});

  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: kBrandTextPrimary,
            ),
          ),
        ),
        if (detail != null)
          Text(
            detail!,
            style: const TextStyle(fontSize: 13, color: kBrandTextSecondary),
          ),
      ],
    );
  }
}

/// A readable light instrument face with a pearl highlight and etched marks.
class DialPlate extends StatelessWidget {
  const DialPlate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), kDialFace, Color(0xFFDDF3F3)],
        ),
        borderRadius: BorderRadius.circular(kRadiusLg),
        border: Border.all(color: const Color(0xFFB8D8E1)),
        boxShadow: kShadowRaised,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kSpace5, kSpace3, kSpace5, kSpace3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const _Graduations(),
            const SizedBox(height: kSpace3),
            child,
            const SizedBox(height: kSpace3),
            const _Graduations(),
          ],
        ),
      ),
    );
  }
}

class _Graduations extends StatelessWidget {
  const _Graduations();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 9,
      child: CustomPaint(painter: const _GraduationPainter()),
    );
  }
}

class _GraduationPainter extends CustomPainter {
  const _GraduationPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..strokeWidth = 1;
    for (var i = 0; i <= 30; i++) {
      final major = i % 5 == 0;
      final x = 1 + (size.width - 2) * i / 30;
      paint.color = major ? kDialMark : const Color(0xFF84ADB8);
      canvas.drawLine(Offset(x, major ? 0 : 4), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GraduationPainter oldDelegate) => false;
}

class DialReadout extends StatelessWidget {
  const DialReadout(
    this.value, {
    super.key,
    this.size = 46,
    this.color = kDialLight,
    this.alignment = TextAlign.start,
  });

  final String value;
  final double size;
  final Color color;
  final TextAlign alignment;

  @override
  Widget build(BuildContext context) => Text(
    value,
    textAlign: alignment,
    style: TextStyle(
      fontFamily: 'monospace',
      fontSize: size,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: color,
      height: 1.12,
      letterSpacing: -1,
    ),
  );
}

class DialAction extends StatelessWidget {
  const DialAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.secondary = false,
    this.onDark = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool secondary;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final content = Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: kSpace2,
      runSpacing: kSpace1,
      children: [
        Icon(icon, size: 21),
        Text(label, textAlign: TextAlign.center),
      ],
    );
    return secondary
        ? OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              foregroundColor: onDark ? kDialLight : kBrandTextPrimary,
              side: BorderSide(color: onDark ? kDialMark : kBrandOutline),
              minimumSize: const Size(48, 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            child: content,
          )
        : FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              foregroundColor: onDark ? kDialFace : Colors.white,
              backgroundColor: onDark ? kDialMark : kBrandCopperAction,
              minimumSize: const Size(48, 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            child: content,
          );
  }
}

/// A lock-screen instrument that remains usable when text or the keyboard
/// reduces the available height. The marked swipe area retains its gesture
/// even when the rest of the screen needs to scroll.
class DialLockLayout extends StatelessWidget {
  const DialLockLayout({
    super.key,
    required this.time,
    required this.date,
    required this.title,
    required this.children,
    required this.swipeProgress,
    required this.onSwipeUpdate,
    required this.onSwipeEnd,
    this.onTap,
  });

  final String time;
  final String date;
  final String title;
  final List<Widget> children;
  final Animation<double> swipeProgress;
  final GestureDragUpdateCallback? onSwipeUpdate;
  final GestureDragEndCallback? onSwipeEnd;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F7F8),
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onVerticalDragUpdate: onSwipeUpdate,
          onVerticalDragEnd: onSwipeEnd,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              primary: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: kDialScreenPadding,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DialPlate(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              title,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 19,
                                color: kDialLight,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            DialReadout(time, alignment: TextAlign.center),
                            Text(
                              date,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: kDialMark),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: kSpace5),
                      if (onSwipeUpdate != null) ...[
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragUpdate: onSwipeUpdate,
                          onVerticalDragEnd: onSwipeEnd,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: kSpace3,
                            ),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.keyboard_double_arrow_up,
                                  color: kDialMark,
                                ),
                                const Text(
                                  '上划关闭',
                                  style: TextStyle(color: kDialLight),
                                ),
                                const SizedBox(height: kSpace2),
                                AnimatedBuilder(
                                  animation: swipeProgress,
                                  builder: (_, _) => LinearProgressIndicator(
                                    value: swipeProgress.value,
                                    color: kDialMark,
                                    backgroundColor: const Color(0xFFD3E8EE),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: kSpace3),
                      ],
                      ...children,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

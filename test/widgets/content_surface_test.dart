import 'package:alarm_clock/app.dart';
import 'package:alarm_clock/widgets/content_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('software and high contrast keep the original content surface', (
    tester,
  ) async {
    Future<BoxDecoration> mount({required bool highContrast}) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(highContrast: highContrast),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Builder(
              builder: (context) => DecoratedBox(
                key: const ValueKey('content-surface'),
                decoration: contentSurfaceDecoration(
                  context,
                  radius: kRadiusMd,
                  borderWidth: 1,
                  fallbackBorder: highContrast
                      ? kBrandTextSecondary
                      : kBrandOutlineVariant,
                ),
              ),
            ),
          ),
        ),
      );
      return tester
              .widget<DecoratedBox>(
                find.byKey(const ValueKey('content-surface')),
              )
              .decoration
          as BoxDecoration;
    }

    final software = await mount(highContrast: false);
    expect(software.color, kBrandSurface);
    expect(software.gradient, isNull);
    expect((software.border! as Border).top.color, kBrandOutlineVariant);

    final contrast = await mount(highContrast: true);
    expect(contrast.color, kBrandSurface);
    expect(contrast.gradient, isNull);
    expect((contrast.border! as Border).top.color, kBrandTextSecondary);
    expect(find.byType(BackdropFilter), findsNothing);
  });
}

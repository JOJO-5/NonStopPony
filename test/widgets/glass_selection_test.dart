import 'package:alarm_clock/widgets/glass_selection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget fixture({required bool highContrast}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(highContrast: highContrast),
      child: const Center(
        child: SizedBox(width: 64, height: 52, child: GlassSelection()),
      ),
    ),
  );

  testWidgets('ordinary glass filters only its clipped decoration', (
    tester,
  ) async {
    await tester.pumpWidget(fixture(highContrast: false));
    final clip = find.byType(ClipRRect);
    final filter = find.descendant(
      of: clip,
      matching: find.byType(ImageFiltered),
    );
    expect(filter, findsOneWidget);
    final source = tester.widget<ImageFiltered>(filter).child! as DecoratedBox;
    expect((source.decoration as BoxDecoration).gradient, isNotNull);
    expect(source.child, isNull);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('high contrast uses an opaque selection without a filter', (
    tester,
  ) async {
    await tester.pumpWidget(fixture(highContrast: true));
    expect(find.byType(GlassSelection), findsOneWidget);
    expect(find.byType(ImageFiltered), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

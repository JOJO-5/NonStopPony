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

  testWidgets('the software lens is readable without shader or blur', (
    tester,
  ) async {
    await tester.pumpWidget(fixture(highContrast: false));
    final surface = find.descendant(
      of: find.byType(GlassSelection),
      matching: find.byType(DecoratedBox),
    );
    final decoration =
        tester.widget<DecoratedBox>(surface).decoration as BoxDecoration;
    expect(decoration.color?.a, 1);
    expect(find.byType(ImageFiltered), findsNothing);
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

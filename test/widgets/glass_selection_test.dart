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

  testWidgets('ordinary glass paints a clipped backdrop on Skia', (tester) async {
    await tester.pumpWidget(fixture(highContrast: false));
    expect(find.byType(ClipRRect), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('high contrast uses an opaque selection without a filter', (tester) async {
    await tester.pumpWidget(fixture(highContrast: true));
    expect(find.byType(GlassSelection), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

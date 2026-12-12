import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auralis/ui/liquid_glass.dart';

void main() {
  testWidgets('LiquidPress uses a simple ripple without scale animation', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: LiquidPress(
            onTap: () => taps++,
            child: const SizedBox(width: 80, height: 48),
          ),
        ),
      ),
    );

    expect(find.byType(AnimatedScale), findsNothing);
    await tester.tap(find.byType(InkWell));
    expect(taps, 1);
  });

  testWidgets('Glass does not use real blur by default', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Glass(
          child: SizedBox(width: 40, height: 40),
        ),
      ),
    );

    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('compact surfaces can opt into blur when enabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: GlassQuality(
          realBlurEnabled: true,
          child: Glass(
            blur: true,
            child: SizedBox(width: 40, height: 40),
          ),
        ),
      ),
    );

    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('the global light setting overrides a local blur opt-in', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: GlassQuality(
          realBlurEnabled: false,
          child: Glass(
            blur: true,
            child: SizedBox(width: 40, height: 40),
          ),
        ),
      ),
    );

    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('non-blurred cards stay blur-free in high quality mode', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: GlassQuality(
          realBlurEnabled: true,
          child: Glass(
            blur: false,
            child: SizedBox(width: 40, height: 40),
          ),
        ),
      ),
    );

    expect(find.byType(BackdropFilter), findsNothing);
  });
}

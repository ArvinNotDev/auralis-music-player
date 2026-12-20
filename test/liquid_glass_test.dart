import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auralis/app/graphic_mode.dart';
import 'package:auralis/music/app_controller.dart';
import 'package:auralis/ui/liquid_glass.dart';

void _noop() {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const roles = [
    GlassRole.content,
    GlassRole.floating,
    GlassRole.compact,
    GlassRole.repeatedContent,
    GlassRole.dock,
    GlassRole.miniPlayer,
  ];

  Widget surfaces(
    GraphicMode mode, {
    Brightness brightness = Brightness.dark,
  }) => MaterialApp(
    theme: ThemeData(brightness: brightness),
    home: GlassQuality(
      mode: mode,
      child: Scaffold(
        body: Column(
          children: [
            for (final role in roles)
              Glass(
                key: ValueKey(role),
                role: role,
                child: const SizedBox(width: 40, height: 24),
              ),
          ],
        ),
      ),
    ),
  );

  testWidgets('Lite renders no BackdropFilters', (tester) async {
    await tester.pumpWidget(surfaces(GraphicMode.lite));
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('Medium blurs only the Dock and MiniPlayer', (tester) async {
    await tester.pumpWidget(surfaces(GraphicMode.medium));
    expect(find.byType(BackdropFilter), findsNWidgets(2));
    for (final role in roles) {
      final hasBlur = role == GlassRole.dock || role == GlassRole.miniPlayer;
      expect(
        find.descendant(
          of: find.byKey(ValueKey(role)),
          matching: find.byType(BackdropFilter),
        ),
        hasBlur ? findsOneWidget : findsNothing,
        reason: '$role blur policy in Medium',
      );
    }
  });

  testWidgets('Liquid Glass blurs major and floating surfaces only', (
    tester,
  ) async {
    await tester.pumpWidget(surfaces(GraphicMode.liquidGlass));
    expect(find.byType(BackdropFilter), findsNWidgets(4));
    for (final role in roles) {
      final hasBlur = const {
        GlassRole.content,
        GlassRole.floating,
        GlassRole.dock,
        GlassRole.miniPlayer,
      }.contains(role);
      expect(
        find.descendant(
          of: find.byKey(ValueKey(role)),
          matching: find.byType(BackdropFilter),
        ),
        hasBlur ? findsOneWidget : findsNothing,
        reason: '$role blur policy in Liquid Glass',
      );
    }
  });

  testWidgets('changing modes updates blur after the material transition', (
    tester,
  ) async {
    var mode = GraphicMode.lite;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: Column(
              children: [
                TextButton(
                  onPressed: () => setState(() => mode = GraphicMode.medium),
                  child: const Text('Medium'),
                ),
                GlassQuality(
                  mode: mode,
                  child: const Glass(
                    key: ValueKey('surface'),
                    role: GlassRole.dock,
                    child: SizedBox(width: 80, height: 40),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);
    await tester.tap(find.text('Medium'));
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsOneWidget);
    await tester.pumpWidget(surfaces(GraphicMode.liquidGlass));
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNWidgets(4));
  });

  testWidgets('LiquidPress keeps its small press animation in every mode', (
    tester,
  ) async {
    for (final mode in GraphicMode.values) {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: GlassQuality(
            mode: mode,
            child: Material(
              child: LiquidPress(
                onTap: () => taps++,
                child: const SizedBox(width: 80, height: 48),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(AnimatedScale), findsOneWidget, reason: '$mode');
      await tester.tap(find.byType(InkWell));
      expect(taps, 1, reason: '$mode');
      await tester.pumpAndSettle();
    }
  });

  testWidgets('system reduced motion is respected by press feedback', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: LiquidPress(
            onTap: _noop,
            child: SizedBox(width: 80, height: 48),
          ),
        ),
      ),
    );
    expect(find.byType(AnimatedScale), findsNothing);
  });

  for (final brightness in Brightness.values) {
    testWidgets('Liquid Glass supports $brightness theme', (tester) async {
      await tester.pumpWidget(
        surfaces(GraphicMode.liquidGlass, brightness: brightness),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNWidgets(4));
      expect(tester.takeException(), isNull);
    });
  }

  test('graphics mode persists and survives a fresh preference read', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await AppController.persistGraphicMode(
      preferences,
      GraphicMode.liquidGlass,
    );
    expect(preferences.getString('graphic_mode'), 'liquidGlass');
    expect(preferences.getBool('glass_effects'), isTrue);

    await preferences.reload();
    expect(AppController.readGraphicMode(preferences), GraphicMode.liquidGlass);
  });

  test(
    'legacy glass_effects values map to the compatible graphics modes',
    () async {
      SharedPreferences.setMockInitialValues({'glass_effects': false});
      var preferences = await SharedPreferences.getInstance();
      expect(AppController.readGraphicMode(preferences), GraphicMode.lite);

      SharedPreferences.setMockInitialValues({'glass_effects': true});
      preferences = await SharedPreferences.getInstance();
      expect(AppController.readGraphicMode(preferences), GraphicMode.medium);

      SharedPreferences.setMockInitialValues({});
      preferences = await SharedPreferences.getInstance();
      expect(AppController.readGraphicMode(preferences), GraphicMode.medium);
    },
  );
}

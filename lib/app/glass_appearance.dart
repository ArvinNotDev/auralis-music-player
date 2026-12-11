import 'package:flutter/widgets.dart';

enum AuralisGlassMode { frostedGlass, liquidGlass }

class AuralisGlassAppearance extends InheritedWidget {
  const AuralisGlassAppearance({
    required this.mode,
    required super.child,
    super.key,
  });

  final AuralisGlassMode mode;

  static AuralisGlassMode of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AuralisGlassAppearance>()
          ?.mode ??
      AuralisGlassMode.frostedGlass;

  static bool isLiquid(BuildContext context) =>
      of(context) == AuralisGlassMode.liquidGlass;

  @override
  bool updateShouldNotify(AuralisGlassAppearance oldWidget) =>
      mode != oldWidget.mode;
}

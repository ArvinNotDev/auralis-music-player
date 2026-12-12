/// A lightweight tap target. Material supplies a standard ripple without
/// scaling or rebuilding the content on every pointer event.
class LiquidPress extends StatelessWidget {
  const LiquidPress({
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.radius = 20,
    this.strength = .035,
    this.glint = false,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap, onLongPress;

  // Retained for source compatibility; press feedback is intentionally simple.
  final double strength;
  final double radius;
  final bool glint;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: InkWell(
      borderRadius: BorderRadius.circular(radius),
      onTap: onTap,
      onLongPress: onLongPress,
      highlightColor: Colors.transparent,
      child: child,
    ),
  );
}

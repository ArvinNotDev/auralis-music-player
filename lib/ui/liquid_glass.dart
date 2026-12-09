import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

const _liquidSpring = SpringDescription(mass: 1, stiffness: 390, damping: 34);

/// An inexpensive, directional optical coating. Backdrop sampling is reserved
/// for chrome; the same coating works on opaque or unblurred surfaces.
class LensCoating extends CustomPainter {
  const LensCoating(
    this.light, {
    required this.radius,
    this.press = 0,
    this.focus = const Offset(.27, .15),
    this.accent = Colors.transparent,
    this.sheen = 1,
  });
  final bool light;
  final double radius, press, sheen;
  final Offset focus;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      rect.deflate(.55),
      Radius.circular(radius),
    );
    final point = Offset(
      size.width * (.26 + (focus.dx - .26) * press),
      size.height * (.12 + focus.dy * press * .45),
    );
    final paint = Paint();
    canvas.save();
    canvas.clipRRect(shape);
    paint.shader = ui.Gradient.radial(
      point,
      size.longestSide * .65,
      [
        Colors.white.withValues(
          alpha: (light ? .73 : .22) * sheen + press * .15,
        ),
        Colors.white.withValues(alpha: light ? .10 : .025),
        Colors.transparent,
      ],
      [0, .48, 1],
    );
    canvas.drawRect(rect, paint);
    paint.shader = ui.Gradient.linear(
      rect.topCenter,
      rect.bottomCenter,
      [
        Colors.transparent,
        accent.withValues(alpha: .13 + .09 * press),
        Colors.black.withValues(alpha: light ? .085 : .20),
      ],
      [0, .72, 1],
    );
    canvas.drawRect(rect, paint);
    canvas.restore();
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomRight,
        [
          Colors.white.withValues(alpha: light ? .96 : .43),
          (light ? const Color(0xff24473e) : Colors.white).withValues(
            alpha: .14,
          ),
          Colors.white.withValues(alpha: light ? .65 : .24),
        ],
        [0, .57, 1],
      );
    canvas.drawRRect(shape, paint);
  }

  @override
  bool shouldRepaint(LensCoating old) =>
      old.light != light ||
      old.press != press ||
      old.focus != focus ||
      old.radius != radius ||
      old.accent != accent ||
      old.sheen != sheen;
}

class GlassQuality extends InheritedWidget {
  const GlassQuality({required this.enabled, required super.child, super.key});
  final bool enabled;
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassQuality>()?.enabled ??
      true;
  @override
  bool updateShouldNotify(GlassQuality oldWidget) =>
      enabled != oldWidget.enabled;
}

class Glass extends StatelessWidget {
  const Glass({
    required this.child,
    this.radius = 24,
    this.elevation = true,
    this.blur = true,
    this.accented = false,
    super.key,
  });
  final Widget child;
  final double radius;
  final bool elevation, blur, accented;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    final shape = BorderRadius.circular(radius);
    final useBlur = blur && GlassQuality.of(context);
    final surface = Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              (accented
                      ? Color.alphaBlend(
                          colors.primary.withValues(alpha: .50),
                          colors.surfaceContainerHigh,
                        )
                      : colors.surfaceContainerHigh)
                  .withValues(alpha: useBlur ? .80 : 1),
              colors.surface.withValues(alpha: useBlur ? .72 : 1),
            ],
          ),
        ),
        child: CustomPaint(
          foregroundPainter: LensCoating(
            light,
            radius: radius,
            accent: colors.secondary,
          ),
          child: child,
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          if (elevation)
            BoxShadow(
              color: colors.shadow.withValues(alpha: light ? .105 : .24),
              blurRadius: 20,
              offset: const Offset(0, 7),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: useBlur
            ? BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 11, sigmaY: 11),
                child: surface,
              )
            : surface,
      ),
    );
  }
}

/// Keeps native InkWell keyboard focus, semantics and gesture arbitration while
/// moving only the visual child, never the hit target.
class LiquidPress extends StatefulWidget {
  const LiquidPress({
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.radius = 20,
    this.strength = .055,
    this.glint = true,
    super.key,
  });
  final Widget child;
  final VoidCallback? onTap, onLongPress;
  final double radius, strength;
  final bool glint;
  @override
  State<LiquidPress> createState() => _LiquidPressState();
}

class _LiquidPressState extends State<LiquidPress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController.unbounded(
    vsync: this,
  );
  Offset _focus = const Offset(.27, .15);

  void _compress(bool down) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    final target = down ? 1.0 : 0.0;
    if (down) {
      _motion.animateTo(
        target,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOutCubic,
      );
    } else {
      _motion.animateWith(
        SpringSimulation(
          _liquidSpring,
          _motion.value,
          target,
          _motion.velocity,
        ),
      );
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: InkWell(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onHighlightChanged: _compress,
      borderRadius: BorderRadius.circular(widget.radius),
      onTapDown: (details) {
        final size = context.size;
        if (size != null && !size.isEmpty) {
          _focus = Offset(
            (details.localPosition.dx / size.width).clamp(0.0, 1.0).toDouble(),
            (details.localPosition.dy / size.height).clamp(0.0, 1.0).toDouble(),
          );
        }
      },
      child: AnimatedBuilder(
        animation: _motion,
        child: widget.child,
        builder: (context, child) {
          final p = MediaQuery.disableAnimationsOf(context)
              ? 0.0
              : _motion.value.clamp(0.0, 1.0).toDouble();
          return Transform.scale(
            scaleX: 1 - widget.strength * p * .83,
            scaleY: 1 - widget.strength * p,
            child: CustomPaint(
              foregroundPainter: !widget.glint || p <= .01
                  ? null
                  : _ContactGlint(_focus, p, widget.radius),
              child: child,
            ),
          );
        },
      ),
    ),
  );
}

class _ContactGlint extends CustomPainter {
  const _ContactGlint(this.focus, this.press, this.radius);
  final Offset focus;
  final double press, radius;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final center = Offset(size.width * focus.dx, size.height * focus.dy);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()
        ..shader = ui.Gradient.radial(center, size.longestSide * .65, [
          Colors.white.withValues(alpha: .20 * press),
          Colors.transparent,
        ]),
    );
  }

  @override
  bool shouldRepaint(_ContactGlint old) =>
      old.press != press || old.focus != focus || old.radius != radius;
}

class LiquidIcon extends StatelessWidget {
  const LiquidIcon({
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    this.iconSize = 23,
    this.color,
    this.isSelected,
    this.selectedIcon,
    this.size = 48,
    this.lens = false,
    this.prominent = false,
    super.key,
  });
  const LiquidIcon.filledTonal({
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    this.iconSize = 23,
    this.color,
    this.isSelected,
    this.selectedIcon,
    this.size = 48,
    this.lens = true,
    this.prominent = false,
    super.key,
  });
  final String tooltip;
  final VoidCallback? onPressed;
  final Widget icon;
  final Widget? selectedIcon;
  final double iconSize, size;
  final Color? color;
  final bool lens, prominent;
  final bool? isSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final glyph = SizedBox.square(
      dimension: size,
      child: Center(
        child: IconTheme.merge(
          data: IconThemeData(
            size: iconSize,
            color: onPressed == null
                ? colors.onSurface.withValues(alpha: .38)
                : color ?? (prominent ? colors.onPrimary : colors.onSurface),
          ),
          child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 175),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween(begin: .87, end: 1.0).animate(animation),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey(isSelected),
              child: isSelected == true ? selectedIcon ?? icon : icon,
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: isSelected,
      enabled: onPressed != null,
      child: Tooltip(
        message: tooltip,
        child: LiquidPress(
          radius: size / 2,
          strength: size >= 60 ? .095 : .058,
          onTap: onPressed,
          child: prominent
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.primary,
                    boxShadow: [
                      BoxShadow(
                        color: colors.primary.withValues(alpha: .27),
                        blurRadius: 18,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: CustomPaint(
                    foregroundPainter: LensCoating(
                      colors.brightness == Brightness.light,
                      radius: size / 2,
                      accent: colors.secondary,
                      sheen: .44,
                    ),
                    child: glyph,
                  ),
                )
              : lens
              ? Glass(
                  radius: size / 2,
                  blur: false,
                  elevation: false,
                  accented: true,
                  child: glyph,
                )
              : glyph,
        ),
      ),
    );
  }
}

class LiquidAction extends StatelessWidget {
  const LiquidAction({
    required this.onPressed,
    required this.label,
    this.icon,
    this.secondary = false,
    super.key,
  });
  const LiquidAction.icon({
    required this.onPressed,
    required this.label,
    required this.icon,
    this.secondary = false,
    super.key,
  });
  final VoidCallback? onPressed;
  final Widget label;
  final Widget? icon;
  final bool secondary;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = onPressed == null
        ? colors.onSurface.withValues(alpha: .44)
        : secondary
        ? colors.onSurface
        : colors.onPrimary;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: LiquidPress(
        onTap: onPressed,
        radius: 17,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: onPressed == null
                ? colors.surfaceContainerHigh
                : secondary
                ? colors.surfaceContainerHigh
                : colors.primary,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(
              color: colors.onSurface.withValues(alpha: secondary ? .10 : .06),
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  color: foreground,
                  fontWeight: FontWeight.w700,
                ),
                child: icon == null
                    ? label
                    : Wrap(
                        spacing: 8,
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          IconTheme(
                            data: IconThemeData(color: foreground, size: 19),
                            child: icon!,
                          ),
                          label,
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

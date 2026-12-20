import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app/graphic_mode.dart';

/// Directional edge light. No backdrop sampling or offscreen layer.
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
    if (size.shortestSide <= 1 || sheen <= 0) return;
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final amount = press.clamp(0.0, 1.0).toDouble();
    final gain = sheen * (1 + .24 * amount);
    Color edge(Color color, double alpha) => color.withValues(
      alpha: (alpha * gain).clamp(0.0, 1.0).toDouble(),
    );

    if (amount > .01 && accent.a > 0) {
      final point = Offset(
        focus.dx.clamp(0.0, 1.0).toDouble() * size.width,
        focus.dy.clamp(0.0, 1.0).toDouble() * size.height,
      );
      canvas.drawRRect(
        shape,
        Paint()
          ..shader = ui.Gradient.radial(
            point,
            size.longestSide * .76,
            [edge(accent, .085 * amount * accent.a), accent.withValues(alpha: 0)],
          ),
      );
    }

    final width = light ? .8 : .9;
    // A soft lower return gives the surface depth without another layer or
    // another blur pass.
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(
      Rect.fromLTWH(0, size.height * .72, size.width, size.height * .28),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, size.height * .72),
          Offset(0, size.height),
          [
            Colors.transparent,
            edge(Colors.black, light ? .035 : .10),
          ],
        ),
    );
    canvas.restore();

    canvas.drawRRect(
      shape.deflate(width / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          [
            edge(Colors.white, light ? .48 : .24),
            edge(Colors.white, light ? .23 : .10),
            edge(light ? Colors.black : Colors.white, light ? .075 : .055),
            edge(Colors.white, light ? .31 : .17),
          ],
          const [0, .30, .68, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(LensCoating oldDelegate) =>
      oldDelegate.light != light ||
      oldDelegate.press != press ||
      oldDelegate.radius != radius ||
      oldDelegate.focus != focus ||
      oldDelegate.accent != accent ||
      oldDelegate.sheen != sheen;
}

enum GlassRole { content, floating, compact, repeatedContent, dock, miniPlayer }

/// Restrained role-based blur values, in logical pixels.
abstract final class GlassBlurTokens {
  static const content = 6.0;
  static const floating = 6.0;
  static const dock = 3.0;
  static const miniPlayer = 2.0;

  static double forRole(GlassRole role) => switch (role) {
    GlassRole.content => content,
    GlassRole.floating => floating,
    GlassRole.dock => dock,
    GlassRole.miniPlayer => miniPlayer,
    GlassRole.compact || GlassRole.repeatedContent => 0,
  };
}

/// Applies the selected rendering profile to every glass surface.
class GlassQuality extends InheritedWidget {
  const GlassQuality({
    required this.mode,
    required super.child,
    super.key,
  });

  final GraphicMode mode;

  static bool allowsRealBlur(
    BuildContext context, {
    GlassRole role = GlassRole.content,
  }) {
    final mode = context
        .dependOnInheritedWidgetOfExactType<GlassQuality>()
        ?.mode;
    return switch (mode) {
      GraphicMode.lite || null => false,
      GraphicMode.medium =>
        role == GlassRole.dock || role == GlassRole.miniPlayer,
      GraphicMode.liquidGlass =>
          role != GlassRole.compact && role != GlassRole.repeatedContent,
    };
  }

  static double blurSigma(BuildContext context, {required GlassRole role}) =>
      allowsRealBlur(context, role: role) ? GlassBlurTokens.forRole(role) : 0;

  @override
  bool updateShouldNotify(GlassQuality oldWidget) =>
      mode != oldWidget.mode;
}

class Glass extends StatelessWidget {
  const Glass({
    required this.child,
    this.radius = 24,
    this.elevation = false,
    this.role = GlassRole.content,
    this.accented = false,
    this.clipContent = true,
    this.backdropKey,
    super.key,
  });

  final Widget child;
  final double radius;
  final bool elevation, accented, clipContent;
  final GlassRole role;

  /// Share only between non-overlapping filters with the same blur.
  final BackdropKey? backdropKey;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    final corners = BorderRadius.circular(radius);
    final blurSigma = GlassQuality.blurSigma(context, role: role);
    final useBlur = blurSigma > 0;
    final base = accented
        ? Color.alphaBlend(
            colors.primary.withValues(alpha: light ? .10 : .15),
            colors.surface,
          )
        : colors.surface;
    final highlight = Color.alphaBlend(
      Colors.white.withValues(alpha: light ? .22 : .105),
      base,
    );
    final foot = Color.alphaBlend(
      colors.onSurface.withValues(alpha: light ? .045 : .035),
      base,
    );

    // A quiet centre for text and a small return of light at the lower edge.
    // Without real blur the entire fill stays opaque, even over artwork.
    final surface = CustomPaint(
      foregroundPainter: LensCoating(
        light,
        radius: radius,
        sheen: elevation ? 1 : .76,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: corners,
          gradient: LinearGradient(
            begin: const Alignment(-.75, -1),
            end: const Alignment(.60, 1),
            stops: const [0, .42, .83, 1],
            colors: [
              highlight.withValues(alpha: useBlur ? (light ? .58 : .50) : 1),
              base.withValues(alpha: useBlur ? (light ? .42 : .37) : 1),
              foot.withValues(alpha: useBlur ? (light ? .52 : .44) : 1),
              base.withValues(alpha: useBlur ? (light ? .47 : .40) : 1),
            ],
          ),
        ),
        child: child,
      ),
    );
    final filtered = useBlur
        ? BackdropFilter(
            backdropGroupKey: backdropKey,
            filter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
            child: surface,
          )
        : surface;
    final clipped = useBlur || clipContent
        ? ClipRRect(borderRadius: corners, child: filtered)
        : filtered;
    final transitioned = MediaQuery.disableAnimationsOf(context)
        ? clipped
        : AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            reverseDuration: const Duration(milliseconds: 180),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: KeyedSubtree(
              key: ValueKey(useBlur),
              child: clipped,
            ),
          );
    if (!elevation) return transitioned;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: light ? .095 : .19),
            blurRadius: 9,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: transitioned,
    );
  }
}

/// The hit target stays fixed. Only the visual child responds to pressure.
class LiquidPress extends StatefulWidget {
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
  final double strength, radius;
  final bool glint;

  @override
  State<LiquidPress> createState() => _LiquidPressState();
}

class _LiquidPressState extends State<LiquidPress> {
  bool _pressed = false;

  void _highlight(bool value) {
    if (mounted && value != _pressed) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = widget.onTap != null || widget.onLongPress != null;
    final strength = widget.strength.clamp(0.0, .10).toDouble();
    final animate = enabled && strength > 0 &&
        !MediaQuery.disableAnimationsOf(context);
    final corners = BorderRadius.circular(widget.radius);
    Widget content = widget.child;
    final showGlint = widget.glint || !animate;
    if (showGlint) {
      content = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: corners,
          gradient: !_pressed || !enabled
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: .15),
                    Colors.white.withValues(alpha: 0),
                  ],
                ),
        ),
        child: content,
      );
    }
    if (animate) {
      content = AnimatedScale(
        scale: _pressed ? 1.0 - strength : 1.0,
        duration: Duration(milliseconds: _pressed ? 85 : 260),
        curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
        child: content,
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: corners,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onHighlightChanged: _highlight,
        splashFactory: NoSplash.splashFactory,
        overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.focused)) {
            return colors.primary.withValues(alpha: .14);
          }
          if (states.contains(WidgetState.hovered)) {
            return colors.primary.withValues(alpha: .06);
          }
          return Colors.transparent;
        }),
        child: content,
      ),
    );
  }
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
    final enabled = onPressed != null;
    final glyph = SizedBox.square(
      dimension: size,
      child: Center(
        child: IconTheme.merge(
          data: IconThemeData(
            size: iconSize,
            color: !enabled
                ? colors.onSurface.withValues(alpha: .38)
                : color ?? (prominent ? colors.onPrimary : colors.onSurface),
          ),
          child: isSelected == true ? selectedIcon ?? icon : icon,
        ),
      ),
    );

    Widget surface = glyph;
    if (prominent) {
      surface = DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: enabled ? _primaryFinish(colors) : null,
          color: enabled ? null : colors.surfaceContainerHigh,
        ),
        child: glyph,
      );
    } else if (lens) {
      surface = Glass(
        radius: size / 2,
        role: GlassRole.compact,
        clipContent: false,
        accented: enabled,
        child: glyph,
      );
    }

    return Semantics(
      button: true,
      selected: isSelected,
      enabled: enabled,
      child: Tooltip(
        message: tooltip,
        child: LiquidPress(
          onTap: onPressed,
          radius: size / 2,
          strength: size >= 60 ? .04 : .032,
          glint: lens || prominent,
          child: surface,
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
    final enabled = onPressed != null;
    final primary = enabled && !secondary;
    final foreground = !enabled
        ? colors.onSurface.withValues(alpha: .44)
        : secondary
            ? colors.onSurface
            : colors.onPrimary;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        child: Center(
          child: DefaultTextStyle.merge(
            textAlign: TextAlign.center,
            style: TextStyle(color: foreground, fontWeight: FontWeight.w700),
            child: icon == null
                ? label
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconTheme(
                        data: IconThemeData(color: foreground, size: 19),
                        child: icon!,
                      ),
                      const SizedBox(width: 8),
                      Flexible(child: label),
                    ],
                  ),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      child: LiquidPress(
        onTap: onPressed,
        radius: 17,
        strength: .025,
        glint: true,
        child: enabled && secondary
            ? Glass(radius: 17, role: GlassRole.compact, child: content)
            : DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(17),
                  gradient: primary ? _primaryFinish(colors) : null,
                  color: primary ? null : colors.surfaceContainerHigh,
                ),
                child: content,
              ),
      ),
    );
  }
}

LinearGradient _primaryFinish(ColorScheme colors) => LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  stops: const [0, .56, 1],
  colors: [
    Color.alphaBlend(colors.onPrimary.withValues(alpha: .095), colors.primary),
    colors.primary,
    Color.alphaBlend(colors.onPrimary.withValues(alpha: .025), colors.primary),
  ],
);

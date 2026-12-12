import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Inexpensive edge treatment for artwork or other custom-painted surfaces.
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
  // Kept for compatibility with existing callers.
  final Offset focus;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide <= 1) return;
    final shape = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(.5),
      Radius.circular(radius),
    );
    final glow = (.045 * press * sheen).clamp(0.0, 1.0).toDouble();
    if (press > .01 && glow > 0 && accent.a > 0) {
      canvas.drawRRect(shape, Paint()..color = accent.withValues(alpha: glow));
    }
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: light ? .46 : .16),
    );
  }

  @override
  bool shouldRepaint(LensCoating oldDelegate) =>
      oldDelegate.light != light ||
      oldDelegate.press != press ||
      oldDelegate.radius != radius ||
      oldDelegate.accent != accent ||
      oldDelegate.sheen != sheen;
}

/// Controls whether compact glass surfaces may sample the backdrop.
class GlassQuality extends InheritedWidget {
  const GlassQuality({
    required this.realBlurEnabled,
    required super.child,
    super.key,
  });

  final bool realBlurEnabled;

  static bool allowsRealBlur(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<GlassQuality>()
          ?.realBlurEnabled ??
      false;

  @override
  bool updateShouldNotify(GlassQuality oldWidget) =>
      realBlurEnabled != oldWidget.realBlurEnabled;
}

/// Use real blur for a few small floating surfaces, not every list item.
class Glass extends StatelessWidget {
  const Glass({
    required this.child,
    this.radius = 24,
    this.elevation = false,
    this.blur = false,
    this.blurSigma = 3,
    this.accented = false,
    this.clipContent = true,
    this.backdropKey,
    super.key,
  });

  final Widget child;
  final double radius, blurSigma;
  final bool elevation, blur, accented;

  /// May be disabled for non-blurred content that stays inside the corners.
  final bool clipContent;

  /// Optionally share a key across non-overlapping filters with the same blur.
  /// Leave null for surfaces that can overlap (including during animations).
  final BackdropKey? backdropKey;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    final corners = BorderRadius.circular(radius);
    final useBlur =
        blur && blurSigma > 0 && GlassQuality.allowsRealBlur(context);
    final base = accented
        ? Color.alphaBlend(
            colors.primary.withValues(alpha: light ? .10 : .15),
            colors.surface,
          )
        : colors.surface;
    final highlight = Color.alphaBlend(
      Colors.white.withValues(alpha: light ? .32 : .12),
      base,
    );
    final foot = Color.alphaBlend(
      colors.onSurface.withValues(alpha: light ? .055 : .025),
      base,
    );
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, .48, 1],
          colors: [
            highlight.withValues(alpha: useBlur ? (light ? .83 : .78) : 1),
            base.withValues(alpha: useBlur ? (light ? .64 : .68) : 1),
            foot.withValues(alpha: useBlur ? (light ? .79 : .85) : 1),
          ],
        ),
        border: Border.all(
          color: light
              ? colors.onSurface.withValues(alpha: .085)
              : Colors.white.withValues(alpha: .17),
          width: .75,
        ),
      ),
      child: child,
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
    if (!elevation) return clipped;

    // Keep the shadow outside the clip. No blanket RepaintBoundary: changing
    // pixels behind a BackdropFilter still require backdrop work.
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
      child: clipped,
    );
  }
}

/// A short transform-only press response, without animated optics.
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
  final double strength;
  // Preserved for existing callers; the finish belongs to the surface.
  final double radius;
  final bool glint;

  @override
  State<LiquidPress> createState() => _LiquidPressState();
}

class _LiquidPressState extends State<LiquidPress> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  void didUpdateWidget(covariant LiquidPress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onTap == null) _pressed = false;
  }

  @override
  Widget build(BuildContext context) {
    final animate = !MediaQuery.disableAnimationsOf(context) &&
        widget.strength > 0;
    final trackPress = animate && widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onTapDown: trackPress ? (_) => _setPressed(true) : null,
      onTapUp: trackPress ? (_) => _setPressed(false) : null,
      onTapCancel: widget.onTap != null ? () => _setPressed(false) : null,
      child: animate && widget.onTap != null
          ? AnimatedScale(
              scale: _pressed ? 1 - widget.strength : 1,
              duration: const Duration(milliseconds: 105),
              curve: Curves.easeOutCubic,
              child: widget.child,
            )
          : widget.child,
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
        blur: false,
        elevation: false,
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
          strength: size >= 60 ? .04 : .025,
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
        strength: .025,
        child: enabled && secondary
            ? Glass(radius: 17, blur: false, elevation: false, child: content)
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
  colors: [
    Color.alphaBlend(colors.onPrimary.withValues(alpha: .07), colors.primary),
    colors.primary,
  ],
);

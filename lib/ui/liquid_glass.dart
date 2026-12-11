import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;

import '../app/glass_appearance.dart';

/// Lightweight edge treatment shared by artwork fallbacks and frosted chrome.
/// It avoids animated refraction and multi-pass light simulation.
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
    final shape = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(.55),
      Radius.circular(radius),
    );
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: light ? .42 : .12);
    canvas.drawRRect(shape, border);
    if (press > .01 && accent != Colors.transparent) {
      canvas.drawRRect(
        shape,
        Paint()..color = accent.withValues(alpha: .045 * press * sheen),
      );
    }
  }

  @override
  bool shouldRepaint(LensCoating old) =>
      old.light != light ||
      old.press != press ||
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

/// A restrained frosted surface. Blur is local to chrome rather than applied
/// to every card or row in the application.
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
    if (AuralisGlassAppearance.isLiquid(context)) {
      final shape = liquid.LiquidRoundedSuperellipse(
        borderRadius: radius,
      );
      if (!blur) {
        final solidColor = accented
            ? Color.alphaBlend(
                colors.primary.withValues(alpha: light ? .10 : .15),
                colors.surfaceContainerHigh,
              )
            : null;
        return liquid.GlassContainer.card(
          padding: EdgeInsets.zero,
          shape: shape,
          surfaceStyle: liquid.GlassSurfaceStyle.solid,
          color: solidColor,
          child: child,
        );
      }
      return liquid.GlassContainer(
        useOwnLayer: true,
        quality: liquid.GlassQuality.standard,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        allowElevation: elevation,
        child: child,
      );
    }
    final shape = BorderRadius.circular(radius);
    final useBlur = blur && GlassQuality.of(context);
    final tint = accented
        ? Color.alphaBlend(
            colors.primary.withValues(alpha: light ? .10 : .15),
            colors.surface,
          )
        : colors.surface;
    final opacity = useBlur ? (light ? .84 : .80) : 1.0;
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: tint.withValues(alpha: opacity),
        borderRadius: shape,
        border: Border.all(
          color: colors.onSurface.withValues(alpha: light ? .075 : .10),
          width: .8,
        ),
      ),
      child: child,
    );

    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: shape,
          boxShadow: [
            if (elevation)
              BoxShadow(
                color: colors.shadow.withValues(alpha: light ? .075 : .13),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: ClipRRect(
          borderRadius: shape,
          child: useBlur
              ? BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                  child: surface,
                )
              : surface,
        ),
      ),
    );
  }
}

/// Tap feedback is limited to a short scale response: no ink splash, hover
/// tint, optical distortion, or per-frame custom painting.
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
  final double radius, strength;
  final bool glint;

  @override
  State<LiquidPress> createState() => _LiquidPressState();
}

class _LiquidPressState extends State<LiquidPress> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (MediaQuery.disableAnimationsOf(context) || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    if (AuralisGlassAppearance.isLiquid(context)) {
      final button = liquid.GlassButton.custom(
        onTap: widget.onTap ?? () {},
        enabled: widget.onTap != null,
        width: null,
        height: null,
        shape: liquid.LiquidRoundedSuperellipse(
          borderRadius: widget.radius,
        ),
        useOwnLayer: true,
        quality: liquid.GlassQuality.standard,
        style: liquid.GlassButtonStyle.transparent,
        interactionScale: 1 - widget.strength,
        stretch: .12,
        child: widget.child,
      );
      return widget.onLongPress == null
          ? button
          : GestureDetector(
              onLongPress: widget.onLongPress,
              child: button,
            );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onTapDown: widget.onTap == null ? null : (_) => _setPressed(true),
      onTapUp: widget.onTap == null ? null : (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? 1 - widget.strength : 1,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 105),
        curve: Curves.easeOutCubic,
        child: widget.child,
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
    if (AuralisGlassAppearance.isLiquid(context)) {
      final glyph = IconTheme.merge(
        data: IconThemeData(
          size: iconSize,
          color: onPressed == null
              ? colors.onSurface.withValues(alpha: .38)
              : color ?? (prominent ? colors.onPrimary : colors.onSurface),
        ),
        child: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 145),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween(begin: .92, end: 1.0).animate(animation),
              child: child,
            ),
          ),
          child: KeyedSubtree(
            key: ValueKey(isSelected),
            child: isSelected == true ? selectedIcon ?? icon : icon,
          ),
        ),
      );
      return Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          selected: isSelected,
          enabled: onPressed != null,
          child: liquid.GlassIconButton(
            icon: glyph,
            onPressed: onPressed,
            size: size,
            iconSize: iconSize,
            iconColor: color,
            style: prominent
                ? liquid.GlassButtonStyle.prominent
                : lens
                    ? liquid.GlassButtonStyle.clear
                    : liquid.GlassButtonStyle.filled,
            tintColor: lens || prominent ? colors.primary : null,
            glowColor: colors.primary,
            useOwnLayer: true,
            quality: liquid.GlassQuality.standard,
            interactionScale: size >= 60 ? .95 : .975,
            semanticLabel: tooltip,
          ),
        ),
      );
    }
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
                : const Duration(milliseconds: 145),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween(begin: .92, end: 1.0).animate(animation),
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

    Widget surface = glyph;
    if (prominent) {
      surface = DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.primary,
          boxShadow: [
            BoxShadow(
              color: colors.primary.withValues(alpha: .16),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: glyph,
      );
    } else if (lens) {
      surface = Glass(
        radius: size / 2,
        blur: false,
        elevation: false,
        accented: true,
        child: glyph,
      );
    }

    return Semantics(
      button: true,
      selected: isSelected,
      enabled: onPressed != null,
      child: Tooltip(
        message: tooltip,
        child: LiquidPress(
          radius: size / 2,
          strength: size >= 60 ? .045 : .025,
          onTap: onPressed,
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
    if (AuralisGlassAppearance.isLiquid(context)) {
      final foreground = onPressed == null
          ? colors.onSurface.withValues(alpha: .44)
          : secondary
              ? colors.onSurface
              : colors.onPrimary;
      return liquid.GlassButton.custom(
        onTap: onPressed ?? () {},
        enabled: onPressed != null,
        width: null,
        height: null,
        shape: const liquid.LiquidRoundedSuperellipse(borderRadius: 17),
        useOwnLayer: true,
        quality: liquid.GlassQuality.standard,
        style: secondary
            ? liquid.GlassButtonStyle.filled
            : liquid.GlassButtonStyle.prominent,
        tintColor: colors.primary,
        interactionScale: .985,
        stretch: .14,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            child: Center(
              child: DefaultTextStyle.merge(
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: foreground,
                  fontWeight: FontWeight.w700,
                ),
                child: icon == null
                    ? label
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          IconTheme(
                            data: IconThemeData(color: foreground, size: 19),
                            child: icon!,
                          ),
                          const SizedBox(width: 8),
                          label,
                        ],
                      ),
              ),
            ),
          ),
        ),
      );
    }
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
        strength: .025,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: onPressed == null
                ? colors.surfaceContainerHigh
                : secondary
                ? colors.surfaceContainerHigh
                : colors.primary,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(
              color: colors.onSurface.withValues(alpha: secondary ? .09 : .055),
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              child: Center(
                child: DefaultTextStyle.merge(
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
                  child: icon == null
                      ? label
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            IconTheme(
                              data: IconThemeData(color: foreground, size: 19),
                              child: icon!,
                            ),
                            const SizedBox(width: 8),
                            label,
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

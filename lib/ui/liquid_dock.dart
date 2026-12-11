// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;

import 'liquid_glass.dart';

class LiquidDock extends StatefulWidget {
  const LiquidDock({
    required this.index,
    required this.items,
    required this.onSelect,
    this.liquidGlass = false,
    this.bottomAccessory,
    this.bottomAccessoryEnabled = true,
    super.key,
  });

  final int index;
  final List<({String label, IconData icon, IconData activeIcon})> items;
  final ValueChanged<int> onSelect;
  final bool liquidGlass;
  final Widget? bottomAccessory;
  final bool bottomAccessoryEnabled;

  @override
  State<LiquidDock> createState() => _LiquidDockState();
}

class _LiquidDockState extends State<LiquidDock>
    with SingleTickerProviderStateMixin {
  static const _spring = SpringDescription(
    mass: 1,
    stiffness: 340,
    damping: 31,
  );
  late final _motion = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.liquidGlass || MediaQuery.disableAnimationsOf(context)) {
      _motion
        ..stop()
        ..value = widget.index.toDouble();
    }
  }

  @override
  void didUpdateWidget(LiquidDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = widget.index.toDouble();
    if (widget.liquidGlass || MediaQuery.disableAnimationsOf(context)) {
      _motion
        ..stop()
        ..value = target;
      return;
    }
    if (oldWidget.index == widget.index) return;
    _motion.animateWith(
      SpringSimulation(
        _spring,
        _motion.value,
        target,
        _motion.velocity,
        snapToEnd: true,
      ),
    );
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  Widget _buildLiquid(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return liquid.GlassTabBar.bottom(
        tabs: [
          for (final item in widget.items)
            liquid.GlassTab(
              label: item.label,
              icon: Icon(item.icon),
              activeIcon: Icon(item.activeIcon),
              glowColor: colors.primary,
            ),
        ],
        selectedIndex: widget.index,
        onTabSelected: widget.onSelect,
        bottomAccessory: widget.bottomAccessory,
        bottomAccessoryEnabled: widget.bottomAccessoryEnabled,
        bottomAccessoryHeight: widget.bottomAccessory == null ? null : 54,
        bottomAccessorySpacing: 8,
        barHeight: 59,
        horizontalPadding: 12,
        verticalPadding: 8,
        spacing: 7,
        iconSize: 22,
        labelFontSize: 10,
        selectedIconColor: colors.primary,
        unselectedIconColor: colors.onSurfaceVariant,
        selectedLabelColor: colors.primary,
        unselectedLabelColor: colors.onSurfaceVariant,
        indicatorColor: colors.primary.withValues(alpha: .19),
        interactionGlowColor: colors.primary,
        quality: liquid.GlassQuality.premium,
        backgroundQuality: liquid.GlassQuality.standard,
        groupBackdrop: true,
        indicatorPinchStrength: 0.28,
        interactionBehavior: liquid.GlassInteractionBehavior.full,
      );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.liquidGlass) return _buildLiquid(context);
    final colors = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final height =
        60.0 +
        (MediaQuery.textScalerOf(context).scale(11) - 11).clamp(0.0, 24.0);
    return Glass(
      radius: 34,
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, bounds) {
              final slot = bounds.maxWidth / widget.items.length;
              return Stack(
                fit: StackFit.expand,
                children: [
                  IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _motion,
                      builder: (context, _) {
                        final position = reduced
                            ? widget.index.toDouble()
                            : _motion.value;
                        final speed = reduced
                            ? 0.0
                            : (_motion.velocity.abs() / 24).clamp(0.0, 1.0);
                        final width = slot * (.86 + .05 * speed);
                        final inset = 2 + 1.5 * speed;
                        final radius = height / 2;
                        final light = colors.brightness == Brightness.light;
                        final start = ((position + .5) * slot - width / 2)
                            .clamp(0.0, bounds.maxWidth - width);
                        return Stack(
                          children: [
                            PositionedDirectional(
                              start: start,
                              width: width,
                              top: inset,
                              bottom: inset,
                              child: CustomPaint(
                                foregroundPainter: LensCoating(
                                  light,
                                  radius: radius,
                                ),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Color.alphaBlend(
                                          Colors.white.withValues(
                                            alpha: light ? .40 : .12,
                                          ),
                                          colors.primary.withValues(alpha: .20),
                                        ),
                                        colors.primary.withValues(alpha: .10),
                                        colors.primary.withValues(alpha: .22),
                                      ],
                                      stops: const [0, .62, 1],
                                    ),
                                    borderRadius: BorderRadius.circular(radius),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  Row(
                    children: [
                      for (final (index, item) in widget.items.indexed)
                        Expanded(
                          child: Semantics(
                            selected: index == widget.index,
                            button: true,
                            label: item.label,
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(28),
                                splashFactory: NoSplash.splashFactory,
                                overlayColor: const WidgetStatePropertyAll(
                                  Colors.transparent,
                                ),
                                focusColor: colors.primary.withValues(
                                  alpha: .14,
                                ),
                                onTap: () => widget.onSelect(index),
                                child: ExcludeSemantics(
                                  child: Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          index == widget.index
                                              ? item.activeIcon
                                              : item.icon,
                                          color: index == widget.index
                                              ? colors.primary
                                              : colors.onSurfaceVariant,
                                          size: 23,
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          item.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: index == widget.index
                                                ? colors.primary
                                                : colors.onSurfaceVariant,
                                            fontSize: 11,
                                            height: 1.1,
                                            fontWeight: index == widget.index
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

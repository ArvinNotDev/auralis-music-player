// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'liquid_glass.dart';

class LiquidDock extends StatefulWidget {
  const LiquidDock({
    required this.index,
    required this.items,
    required this.onSelect,
    super.key,
  });

  final int index;
  final List<({String label, IconData icon, IconData activeIcon})> items;
  final ValueChanged<int> onSelect;

  @override
  State<LiquidDock> createState() => _LiquidDockState();
}

class _LiquidDockState extends State<LiquidDock>
    with SingleTickerProviderStateMixin {
  static const _spring = SpringDescription(
    mass: 1,
    stiffness: 300,
    damping: 19,
  );
  late final _motion = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = widget.index.toDouble();
    }
  }

  @override
  void didUpdateWidget(LiquidDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    final target = widget.index.toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = target;
    } else {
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
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final height =
        60.0 +
        (MediaQuery.textScalerOf(context).scale(11) - 11).clamp(0.0, 24.0);
    return Glass(
      radius: 34,
      blurSigma: 1,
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
                            : (_motion.velocity.abs() / 28).clamp(0.0, 1.0);
                        final width = slot * (.84 + .18 * speed);
                        final inset = 2 + 2.4 * speed;
                        final radius = height / 2;
                        final light = colors.brightness == Brightness.light;
                        final drift =
                            _motion.velocity.sign * slot * .035 * speed;
                        final start =
                            ((position + .5) * slot - width / 2 + drift)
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

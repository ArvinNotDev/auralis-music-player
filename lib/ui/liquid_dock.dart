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
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );

  static const _spring = SpringDescription(
    mass: 1,
    stiffness: 245,
    damping: 29,
  );

  @override
  void didUpdateWidget(LiquidDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    final target = widget.index.toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _position.value = target;
    } else {
      _position.animateWith(
        SpringSimulation(
          _spring,
          _position.value,
          target,
          _position.velocity,
          tolerance: const Tolerance(distance: .002, velocity: .02),
        ),
      );
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final height =
        64.0 +
        (MediaQuery.textScalerOf(context).scale(11) - 11)
            .clamp(0.0, 22.0)
            .toDouble();

    return Glass(
      radius: 36,
      blur: true,
      elevation: true,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, bounds) {
              final slot = bounds.maxWidth / widget.items.length;
              return AnimatedBuilder(
                animation: _position,
                builder: (context, _) {
                  final x = reduced ? widget.index.toDouble() : _position.value;
                  final speed = reduced ? 0.0 : _position.velocity;
                  final stretch = (speed.abs() / 15).clamp(0.0, 1.0).toDouble();
                  final width = slot * (.90 + stretch * .22);
                  final start =
                      ((x + .5 - speed.clamp(-10.0, 10.0) * .006) * slot -
                              width / 2)
                          .clamp(0.0, bounds.maxWidth - width)
                          .toDouble();

                  return Stack(
                    children: [
                      PositionedDirectional(
                        start: start,
                        width: width,
                        top: 2.5,
                        bottom: 2.5,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.primary.withValues(alpha: .14),
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(
                                color: colors.primary.withValues(alpha: .16),
                                width: .7,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (final (index, item) in widget.items.indexed)
                            Expanded(
                              child: Semantics(
                                selected: widget.index == index,
                                button: true,
                                label: item.label,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => widget.onSelect(index),
                                  child: ExcludeSemantics(
                                    child: Builder(
                                      builder: (context) {
                                        final weight = (1 - (index - x).abs())
                                            .clamp(0.0, 1.0)
                                            .toDouble();
                                        final color = Color.lerp(
                                          colors.onSurfaceVariant,
                                          colors.primary,
                                          weight,
                                        )!;
                                        return Center(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Transform.scale(
                                                scale: 1 + weight * .19,
                                                child: Icon(
                                                  weight > .52
                                                      ? item.activeIcon
                                                      : item.icon,
                                                  color: color,
                                                  size: 23,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                item.label,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: color,
                                                  fontSize: 11,
                                                  height: 1.1,
                                                  fontWeight: weight > .52
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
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
              );
            },
          ),
        ),
      ),
    );
  }
}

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
          const SpringDescription(mass: 1, stiffness: 265, damping: 31),
          _position.value,
          target,
          _position.velocity,
          tolerance: const Tolerance(distance: .002, velocity: .015),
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
        54.0 +
        (MediaQuery.textScalerOf(context).scale(11) - 11)
            .clamp(0.0, 32.0)
            .toDouble();
    return Glass(
      radius: 34,
      child: Padding(
        padding: const EdgeInsets.all(5),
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
                  final stretch = (speed.abs() / 13).clamp(0.0, 1.0).toDouble();
                  final width = slot * (.95 + stretch * .32);
                  final inset = 2.0 + stretch * 3;
                  final start =
                      ((x + .5 - speed.clamp(-10.0, 10.0) * .007) * slot -
                              width / 2)
                          .clamp(0.0, bounds.maxWidth - width)
                          .toDouble();
                  return Stack(
                    children: [
                      PositionedDirectional(
                        start: start,
                        width: width,
                        top: inset,
                        bottom: inset,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(30),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  colors.primary.withValues(alpha: .23),
                                  colors.secondary.withValues(alpha: .12),
                                ],
                              ),
                            ),
                            child: CustomPaint(
                              painter: LensCoating(
                                colors.brightness == Brightness.light,
                                radius: 30,
                                accent: colors.primary,
                                press: stretch * .45,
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
                                child: LiquidPress(
                                  radius: 30,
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
                                            children: [
                                              Transform.translate(
                                                offset: Offset(
                                                  0,
                                                  -weight * 1.25,
                                                ),
                                                child: Transform.scale(
                                                  scale: 1 + weight * .13,
                                                  child: Icon(
                                                    weight > .52
                                                        ? item.activeIcon
                                                        : item.icon,
                                                    color: color,
                                                    size: 22,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 3,
                                                    ),
                                                child: Text(
                                                  item.label,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: color,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                  ),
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

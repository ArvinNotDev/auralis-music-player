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
  static const _hold = .082;
  static const _seconds = .54;
  static const _spring = SpringDescription(
    mass: 1,
    stiffness: 320,
    damping: 31,
  );
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 540),
    value: 1,
  );
  late double _origin = widget.index.toDouble();
  double _direction = 1;
  SpringSimulation? _travel;

  double get _position {
    if (_motion.isCompleted || _travel == null) return widget.index.toDouble();
    final elapsed = _motion.value * _seconds - _hold;
    return elapsed <= 0 ? _origin : _travel!.x(elapsed);
  }

  @override
  void didUpdateWidget(LiquidDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    _origin = _motion.isCompleted ? oldWidget.index.toDouble() : _position;
    final target = widget.index.toDouble();
    _direction = target >= _origin ? 1 : -1;
    _travel = SpringSimulation(_spring, _origin, target, 0);
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = 1;
    } else {
      _motion.forward(from: 0);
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
                        final t = reduced ? _seconds : _motion.value * _seconds;
                        final pull = t < _hold
                            ? Curves.easeOut.transform(t / _hold)
                            : 1 -
                                  Curves.easeOutCubic.transform(
                                    ((t - _hold) / .30).clamp(0.0, 1.0),
                                  );
                        final extension = slot * .40 * pull;
                        final width = slot * .91 + extension;
                        final trailingShift = _direction < 0 ? extension : 0.0;
                        final x = reduced ? widget.index.toDouble() : _position;
                        final left = ((x + .045) * slot - trailingShift).clamp(
                          0.0,
                          bounds.maxWidth - width,
                        );
                        final head = Radius.circular(height / 2);
                        final tail = Radius.circular(height / 2 - pull * 10);
                        return Stack(
                          children: [
                            PositionedDirectional(
                              start: left,
                              width: width,
                              top: 2,
                              bottom: 2,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      colors.primary.withValues(alpha: .23),
                                      colors.primary.withValues(alpha: .11),
                                    ],
                                  ),
                                  borderRadius: _direction > 0
                                      ? BorderRadiusDirectional.horizontal(
                                          start: tail,
                                          end: head,
                                        )
                                      : BorderRadiusDirectional.horizontal(
                                          start: head,
                                          end: tail,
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

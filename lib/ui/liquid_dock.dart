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
    stiffness: 320,
    damping: 24,
  );

  late final AnimationController _motion = AnimationController.unbounded(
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
  void didUpdateWidget(covariant LiquidDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;

    final target = widget.index.toDouble();
    final hadSelection =
        oldWidget.index >= 0 && oldWidget.index < oldWidget.items.length;
    final hasSelection =
        widget.index >= 0 && widget.index < widget.items.length;

    if (!hadSelection ||
        !hasSelection ||
        MediaQuery.disableAnimationsOf(context)) {
      _motion.value = target;
      return;
    }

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

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();

    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final scaledLabel = MediaQuery.textScalerOf(context).scale(11);
    final height = 60.0 + (scaledLabel > 11 ? scaledLabel - 11 : 0.0);
    final count = widget.items.length;
    final showIndicator = widget.index >= 0 && widget.index < count;

    return Glass(
      radius: 34,
      blur: true,
      elevation: true,
      blurSigma: 3,
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, bounds) {
              final slot = bounds.maxWidth / count;
              final pillWidth = slot * .86;

              return Stack(
                fit: StackFit.expand,
                children: [
                  if (showIndicator)
                    PositionedDirectional(
                      start: (slot - pillWidth) / 2,
                      top: 2,
                      bottom: 2,
                      width: pillWidth,
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _motion,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(height / 2),
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color.alphaBlend(
                                    Colors.white.withValues(
                                      alpha: light ? .38 : .13,
                                    ),
                                    colors.primary.withValues(alpha: .20),
                                  ),
                                  colors.primary.withValues(alpha: .12),
                                  colors.primary.withValues(alpha: .23),
                                ],
                                stops: const [0, .56, 1],
                              ),
                              border: Border.all(
                                color: Colors.white.withValues(
                                  alpha: light ? .55 : .22,
                                ),
                                width: .8,
                              ),
                            ),
                          ),
                          builder: (context, child) {
                            final position = reduced
                                ? widget.index.toDouble()
                                : _motion.value
                                    .clamp(0.0, count - 1.0)
                                    .toDouble();

                            return Transform.translate(
                              offset: Offset(
                                position * slot * (rtl ? -1 : 1),
                                0,
                              ),
                              child: child,
                            );
                          },
                        ),
                      ),
                    ),
                  Material(
                    type: MaterialType.transparency,
                    child: Row(
                      children: [
                        for (final (index, item) in widget.items.indexed)
                          Expanded(
                            child: _DockItem(
                              label: item.label,
                              icon: index == widget.index
                                  ? item.activeIcon
                                  : item.icon,
                              selected: index == widget.index,
                              onTap: () => widget.onSelect(index),
                            ),
                          ),
                      ],
                    ),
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

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = selected ? colors.primary : colors.onSurfaceVariant;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        excludeFromSemantics: true,
        borderRadius: BorderRadius.circular(28),
        splashFactory: NoSplash.splashFactory,
        overlayColor: WidgetStateProperty.resolveWith<Color?>(
          (states) => states.contains(WidgetState.focused)
              ? colors.primary.withValues(alpha: .14)
              : Colors.transparent,
        ),
        child: ExcludeSemantics(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: foreground, size: 23),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 11,
                    height: 1.1,
                    fontWeight:
                        selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

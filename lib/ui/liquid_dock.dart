import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'liquid_glass.dart';

class LiquidDock extends StatefulWidget {
  const LiquidDock({
    required this.index,
    required this.items,
    required this.onSelect,
    this.haptics = true,
    this.vertical = false,
    super.key,
  });

  final int index;
  final List<({String label, IconData icon, IconData activeIcon})> items;
  /// Set the current page here. Called once on contact and on tab changes.
  final ValueChanged<int> onSelect;
  final bool haptics;
  final bool vertical;

  @override
  State<LiquidDock> createState() => _LiquidDockState();
}

class _LiquidDockState extends State<LiquidDock>
    with TickerProviderStateMixin {
  static const _spring = SpringDescription(
    mass: 1.2,
    stiffness: 365,
    damping: 21,
  );
  static const _release = SpringDescription(
    mass: 1,
    stiffness: 535,
    damping: 19,
  );

  late final AnimationController _pressure;
  int? _pointer;
  int? _preview;
  bool _dragging = false;
  double _start = 0;
  bool _rtl = false;

  late final AnimationController _motion;
  bool _reduced = false;

  static bool _valid(LiquidDock dock) =>
      dock.index >= 0 && dock.index < dock.items.length;

  @override
  void initState() {
    super.initState();
    _pressure = AnimationController.unbounded(vsync: this);
    _motion = AnimationController.unbounded(
      vsync: this,
      value: widget.index.toDouble(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (_rtl != rtl || _reduced != reduced) _reset();
    _rtl = rtl;
    _reduced = reduced;
  }

  @override
  void didUpdateWidget(covariant LiquidDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.vertical != widget.vertical) {
      _reset();
      return;
    }
    final resized = oldWidget.items.length != widget.items.length;
    if (resized) {
      _reset();
      return;
    }
    if (_pointer != null || widget.index == oldWidget.index) return;
    if (!_valid(oldWidget) || !_valid(widget)) {
      _motion.value = widget.index.toDouble();
    } else {
      _settle(widget.index);
    }
  }

  void _reset() {
    _pointer = null;
    _preview = null;
    _dragging = false;
    _pressure.value = 0;
    _motion.value = widget.index.toDouble();
  }

  void _settle(int index) {
    final target = index.toDouble();
    if (_reduced || index < 0 || index >= widget.items.length) {
      _motion.value = target;
      return;
    }
    if (!_motion.isAnimating && _motion.value == target) return;

    // Preserve momentum on quick taps, but limit a reversal's carry-over.
    final velocity = _motion.velocity.clamp(-14.0, 14.0).toDouble();
    _motion.animateWith(
      SpringSimulation(
        _spring,
        _motion.value,
        target,
        velocity,
        tolerance: const Tolerance(distance: .0008, velocity: .025),
        snapToEnd: true,
      ),
    );
  }

  double _position(double x, double width) {
    final fraction = x / width;
    return (_rtl ? 1.0 - fraction : fraction) * widget.items.length - .5;
  }

  int _nearest(double p) =>
      p.round().clamp(0, widget.items.length - 1).toInt();

  void _down(PointerDownEvent event, double width) {
    if (_pointer != null || event.buttons != 1 || width <= 0) return;
    final p = _position(event.localPosition.dx, width);
    final index = _nearest(p);
    _pointer = event.pointer;
    _start = p;
    _dragging = false;
    setState(() => _preview = index);
    if (_valid(widget)) {
      _settle(index);
    } else {
      _motion.value = index.toDouble();
    }
    if (_reduced) {
      _pressure.value = 1;
    } else {
      _pressure.animateTo(1, duration: const Duration(milliseconds: 115),
          curve: Curves.easeOutCubic);
    }
    widget.onSelect(index);
  }

  void _drag(double x, double width) {
    if (_pointer == null || width <= 0) return;
    final p = _position(x, width);
    final current = _preview!;
    // Ignore tiny finger jitter while holding a tab.
    final distance = (p - _start).abs();
    if (!_dragging && distance < .06) return;
    _dragging = true;
    final next = (p - current).abs() > .54 ? _nearest(p) : current;
    if (!_reduced) {
      _motion.value = p.clamp(0.0, widget.items.length - 1.0).toDouble();
    } else {
      _motion.value = next.toDouble();
    }
    if (next == current) return;
    setState(() => _preview = next);
    if (widget.haptics) HapticFeedback.selectionClick();
    widget.onSelect(next);
  }

  void _end(PointerEvent event, {bool cancelled = false}) {
    if (_pointer != event.pointer) return;
    final index = cancelled ? widget.index : _preview!;
    _pointer = null;
    setState(() => _preview = null);
    if (_dragging || cancelled) _settle(index);
    _dragging = false;
    if (_reduced || cancelled) {
      _pressure.value = 0;
    } else {
      _pressure.animateWith(SpringSimulation(
        _release, _pressure.value, 0, 4.5,
        tolerance: const Tolerance(distance: .002, velocity: .03),
        snapToEnd: true,
      ));
    }
    if (!cancelled && widget.haptics) HapticFeedback.lightImpact();
    // Let the parent commit an onSelect delivered in the same frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pointer == null && widget.index != index) {
        _settle(widget.index);
      }
    });
  }

  @override
  void dispose() {
    _pressure.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();

    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    final selected = _preview ?? widget.index;
    final labelSize = MediaQuery.textScalerOf(context).scale(11);
    final height = 60.0 + math.max(0.0, labelSize - 11) * 1.15;
    final radius = (height + 10) / 2;

    if (widget.vertical) return _verticalDock(selected, colors, light);

    final tabs = _tabs(selected, colors, light);
    return Glass(
      radius: radius,
      role: GlassRole.dock,
      elevation: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: light ? .22 : .085),
              Colors.white.withValues(alpha: .012),
              colors.primary.withValues(alpha: light ? .035 : .055),
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: SizedBox(
            height: height,
            child: LayoutBuilder(builder: (context, bounds) {
              final width = bounds.maxWidth;
              return Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (event) => _down(event, width),
                onPointerMove: (event) {
                  if (event.pointer == _pointer) {
                    _drag(event.localPosition.dx, width);
                  }
                },
                onPointerUp: (event) => _end(event),
                onPointerCancel: (event) => _end(event, cancelled: true),
                // Keep icon animations from repainting the glass decoration.
                child: RepaintBoundary(child: tabs),
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _verticalDock(int selected, ColorScheme colors, bool light) {
    final items = widget.items;
    final radius = 28.0;
    return SizedBox(
      width: 82,
      child: Glass(
        radius: radius,
        role: GlassRole.dock,
        elevation: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: light ? .22 : .085),
                Colors.white.withValues(alpha: .012),
                Theme.of(context).colorScheme.primary.withValues(
                  alpha: light ? .035 : .055,
                ),
              ],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (index, item) in items.indexed)
                  SizedBox(
                    height: 54,
                    child: AnimatedContainer(
                      duration: _reduced
                          ? Duration.zero
                          : const Duration(milliseconds: 190),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        color: index == selected
                            ? colors.primary.withValues(alpha: .12)
                            : Colors.transparent,
                      ),
                      child: _DockItem(
                        label: item.label,
                        icon: index == selected ? item.activeIcon : item.icon,
                        selected: index == selected,
                        pressed: false,
                        reduced: _reduced,
                        onTap: () => widget.onSelect(index),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabs(int selected, ColorScheme colors, bool light) {
    final items = widget.items;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_preview != null || _valid(widget))
          IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _BubblePainter(
                  motion: _motion,
                  pressure: _pressure,
                  reduced: _reduced,
                  count: items.length,
                  rtl: _rtl,
                  primary: colors.primary,
                  light: light,
                ),
              ),
            ),
          ),
        Row(
          children: [
            for (final (index, item) in items.indexed)
              Expanded(
                child: _DockItem(
                  label: item.label,
                  icon: index == selected ? item.activeIcon : item.icon,
                  selected: index == selected,
                  pressed: index == _preview,
                  reduced: _reduced,
                  onTap: () => widget.onSelect(index),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

// Paint directly from the spring: no layout or widget rebuild on its ticks.
class _BubblePainter extends CustomPainter {
  _BubblePainter({
    required this.motion,
    required this.pressure,
    required this.reduced,
    required this.count,
    required this.rtl,
    required this.primary,
    required this.light,
  }) : super(repaint: Listenable.merge([motion, pressure]));

  final AnimationController motion, pressure;
  final bool reduced;
  final Paint _glow = Paint();
  final int count;
  final bool rtl;
  final Color primary;
  final bool light;

  Size? _size;
  late RRect _lens;
  late Paint _body;
  late Paint _rim;
  late Paint _shine;
  late Paint _caustic;
  late Paint _shadow;

  // Shaders live in local coordinates and move with the canvas.
  void _prepare(Size size) {
    _size = size;
    final w = size.width / count * .89;
    final h = size.height - 6;
    final rect = Rect.fromCenter(center: Offset.zero, width: w, height: h);
    _lens = RRect.fromRectAndRadius(rect, Radius.circular(h / 2));
    Color white(double a) => Colors.white.withValues(alpha: a);
    Color tint(double a) => primary.withValues(alpha: a);

    _shadow = Paint()..color = Colors.black.withValues(alpha: light ? .045 : .12);
    _body = Paint()
      ..shader = ui.Gradient.linear(
        rect.topCenter,
        rect.bottomCenter,
        [
          Color.alphaBlend(white(light ? .60 : .20), tint(.22)),
          tint(light ? .105 : .14),
          tint(light ? .14 : .18),
          tint(light ? .26 : .30),
        ],
        const [0, .37, .73, 1],
      );
    _rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomRight,
        [
          white(light ? .98 : .72),
          white(light ? .45 : .19),
          tint(.19),
          white(light ? .85 : .48),
        ],
        const [0, .34, .64, 1],
      );
    _shine = Paint()
      ..shader = ui.Gradient.radial(
        Offset(-w * .14, -h * .49),
        math.min(w * .40, h * .59),
        [white(light ? .56 : .24), white(0)],
      );
    _caustic = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45
      ..shader = ui.Gradient.radial(
        Offset(w * .17, h * .47),
        math.min(w * .33, h * .50),
        [white(light ? .92 : .60), white(0)],
      );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.height <= 8 || size.width / count < 8) return;
    if (_size != size) _prepare(size);

    final slot = size.width / count;
    final last = count - 1.0;
    final raw = rtl ? last - motion.value : motion.value;
    final position = raw.clamp(0.0, last).toDouble();
    final speed = motion.velocity * (rtl ? -1 : 1);
    final flow = speed / (speed.abs() + 7.0);
    final stretch = flow.abs();
    // Convert overshoot at the outer tabs into compression, not clipping.
    final impact = math.min(1.0, (raw - position).abs() * 9);
    final cx = (position + .5) * slot;
    final room = math.min(cx, size.width - cx) - 1;
    final glow = pressure.value.clamp(0.0, 1.0).toDouble();
    final lift = reduced ? 0.0 : pressure.value;
    final sx = math.min(
      1.0 + stretch * .55 - impact * .08 + lift * .14,
      room * 2 / _lens.width,
    );

    final sy = math.min(
      1.0 - stretch * .08 + impact * .07 + lift * .10,
      (size.height - 3) / _lens.height,
    );

    canvas.save();
    canvas.translate(cx, size.height / 2);
    canvas.scale(sx, sy);
    canvas.drawRRect(_lens.shift(const Offset(0, 1.4)), _shadow);
    canvas.drawRRect(_lens, _body);
    if (glow > .001) {
      _glow.color = Colors.white.withValues(alpha: glow * (light ? .23 : .105));
      canvas.drawRRect(_lens, _glow);
    }
    canvas.drawRRect(_lens, _rim);
    canvas.drawRRect(_lens.deflate(1.65), _caustic);

    // Let the upper glint lag slightly behind the moving lens.
    canvas.clipRRect(_lens.deflate(.6));
    canvas.translate(-flow * _lens.width * .19, 0);
    canvas.drawRect(_lens.outerRect.inflate(_lens.width * .2), _shine);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BubblePainter oldDelegate) =>
      oldDelegate.pressure != pressure ||
      oldDelegate.reduced != reduced ||
      oldDelegate.motion != motion ||
      oldDelegate.count != count ||
      oldDelegate.rtl != rtl ||
      oldDelegate.primary != primary ||
      oldDelegate.light != light;
}

class _DockItem extends StatefulWidget {
  const _DockItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.pressed,
    required this.reduced,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected, pressed;
  final bool reduced;
  final VoidCallback onTap;

  @override
  State<_DockItem> createState() => _DockItemState();
}

class _DockItemState extends State<_DockItem> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final selected = widget.selected;
    final foreground = selected ? colors.primary : colors.onSurfaceVariant;
    final icon = Icon(widget.icon, color: foreground, size: 23);

    return Semantics(
      button: true,
      selected: selected,
      label: widget.label,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            widget.onTap();
            return null;
          }),
        },
        child: ExcludeSemantics(
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              color: colors.primary.withValues(
                alpha: _focused ? .14 : (_hovered ? .06 : 0),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.reduced)
                  icon
                else
                  AnimatedScale(
                    scale: widget.pressed ? 1.18 : (selected ? 1.08 : 1.0),
                    duration: Duration(milliseconds: widget.pressed ? 135 : 245),
                    curve: widget.pressed ? Curves.easeOutBack : Curves.easeOutCubic,
                    child: icon,
                  ),
                const SizedBox(height: 4),
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 11,
                    height: 1.1,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }
}

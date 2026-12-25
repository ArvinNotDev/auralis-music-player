import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/strings.dart';

const MethodChannel _systemVolumeChannel = MethodChannel(
  'dev.auralis.auralis/system_volume',
);

const _systemVolumePositionKey = 'system_volume_position';

// A normalized value survives layout changes; -1 means use the default position.
final ValueNotifier<double> _systemVolumePosition = ValueNotifier<double>(-1);
bool _systemVolumePositionLoaded = false;
bool _systemVolumePositionTouched = false;

Future<void> _restoreSystemVolumePosition() async {
  try {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getDouble(_systemVolumePositionKey);
    if (!_systemVolumePositionTouched && saved != null && saved.isFinite) {
      _systemVolumePosition.value = saved.clamp(0.0, 1.0).toDouble();
    }
  } on Object {
    // The default placement remains available if preferences cannot be read.
  }
}

void _saveSystemVolumePosition() {
  final value = _systemVolumePosition.value;
  if (value < 0 || !value.isFinite) return;
  unawaited(() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setDouble(_systemVolumePositionKey, value);
    } on Object {
      // Volume controls remain usable if persistence fails.
    }
  }());
}

class _NotchStyle {
  const _NotchStyle._();

 // Geometry
static const double touchWidth = 52;
static const double height = 94;
static const double depth = 30;

static const double shoulderHeight = 24;
static const double shoulderWidth = 12;

static const double roundness = .58;
static const double edgeCurve = .56;

// Position
static const double defaultVerticalFraction = .43;
static const double topSpacing = 16;
static const double minBottomSpacing = 16;

// Appearance
static const double darkOpacity = .73;
static const double lightOpacity = .77;
static const double borderWidth = .7;

static const double iconSize = 18;
static const double iconCenterFromEdge = 15;

static const double indicatorWidth = 10;
static const double indicatorHeight = 2;
static const double indicatorSpacing = 5;

  // Motion
  static const double pressedScale = .92;
  static const double draggingScale = 1.035;
  static const pressDuration = Duration(milliseconds: 110);
  static const releaseDuration = Duration(milliseconds: 260);
}

class SystemVolumeButton extends StatefulWidget {
  const SystemVolumeButton({super.key});

  @override
  State<SystemVolumeButton> createState() => _SystemVolumeButtonState();
}

class _SystemVolumeButtonState extends State<SystemVolumeButton> {
  bool _opening = false;
  bool _pressed = false;
  bool _dragging = false;
  bool _showFocus = false;

  @override
  void initState() {
    super.initState();
    if (!_systemVolumePositionLoaded) {
      _systemVolumePositionLoaded = true;
      unawaited(_restoreSystemVolumePosition());
    }
  }

  Future<void> _showSystemVolume() async {
    if (_opening || _dragging) return;

    _opening = true;
    try {
      await _systemVolumeChannel.invokeMethod<bool>('showSystemVolumeUi');
    } on PlatformException catch (error) {
      debugPrint(
        'Could not show Android volume controls: ${error.message}',
      );
    } on MissingPluginException {
      debugPrint('Android system-volume bridge is unavailable.');
    } finally {
      _opening = false;
    }
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  void _setDragging(bool value) {
    if (_dragging == value && !_pressed) return;
    setState(() {
      _dragging = value;
      _pressed = false;
    });
  }

  void _setFocusHighlight(bool value) {
    if (_showFocus == value) return;
    setState(() => _showFocus = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final label = context.t('Open system volume controls');

    return SizedBox(
      width: _NotchStyle.touchWidth,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availableHeight = constraints.hasBoundedHeight
              ? constraints.maxHeight
              : constraints.constrainHeight(_NotchStyle.height);
          final notchHeight = math.min(_NotchStyle.height, availableHeight);
          final travel = availableHeight - notchHeight;

          final minPosition = math.min(_NotchStyle.topSpacing, travel / 2);
          final maxPosition = travel -
              math.min(_NotchStyle.minBottomSpacing, travel / 2);

          double clampPosition(double value) {
            return value.clamp(minPosition, maxPosition).toDouble();
          }

          double positionFor(double normalized) => clampPosition(
            travel * (normalized < 0
                ? _NotchStyle.defaultVerticalFraction
                : normalized),
          );
          final canDrag = maxPosition > minPosition;

          return SizedBox(
            height: availableHeight,
            child: ValueListenableBuilder<double>(
              valueListenable: _systemVolumePosition,

              // A drag only translates this child; it doesn't rebuild it.
              child: FocusableActionDetector(
                mouseCursor: SystemMouseCursors.click,
                onShowFocusHighlight: _setFocusHighlight,
                shortcuts: const <ShortcutActivator, Intent>{
                  SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
                  SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
                },
                actions: <Type, Action<Intent>>{
                  ActivateIntent: CallbackAction<ActivateIntent>(
                    onInvoke: (_) {
                      _showSystemVolume();
                      return null;
                    },
                  ),
                },
                child: Semantics(
                  button: true,
                  label: label,
                  onTap: _showSystemVolume,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: _showSystemVolume,
                    onTapDown: (_) => _setPressed(true),
                    onTapUp: (_) => _setPressed(false),
                    onTapCancel: () => _setPressed(false),
                    onVerticalDragStart:
                        canDrag ? (_) => _setDragging(true) : null,
                    onVerticalDragUpdate: canDrag
                        ? (details) {
                            final currentPosition = positionFor(
                              _systemVolumePosition.value,
                            );
                            final nextPosition = clampPosition(
                              currentPosition + details.delta.dy,
                            );
                            if (nextPosition != currentPosition) {
                              _systemVolumePositionTouched = true;
                              _systemVolumePosition.value = travel <= 0
                                  ? _NotchStyle.defaultVerticalFraction
                                  : (nextPosition / travel)
                                        .clamp(0.0, 1.0)
                                        .toDouble();
                            }
                          }
                        : null,
                    onVerticalDragEnd: canDrag
                        ? (_) {
                            _setDragging(false);
                            _saveSystemVolumePosition();
                          }
                        : null,
                    onVerticalDragCancel: canDrag
                        ? () {
                            _setDragging(false);
                            _saveSystemVolumePosition();
                          }
                        : null,
                    child: RepaintBoundary(
                      child: SizedBox(
                        width: _NotchStyle.touchWidth,
                        height: notchHeight,
                        child: _NotchFace(
                          colors: theme.colorScheme,
                          isDark: theme.brightness == Brightness.dark,
                          reduceMotion: reduceMotion,
                          pressed: _pressed,
                          dragging: _dragging,
                          focused: _showFocus,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              builder: (context, normalizedPosition, child) {
                final position = positionFor(normalizedPosition);

                // Keep this on the physical right edge, including in RTL.
                return Align(
                  alignment: Alignment.topRight,
                  child: Transform.translate(
                    offset: Offset(0, position),
                    child: child,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _NotchFace extends StatelessWidget {
  const _NotchFace({
    required this.colors,
    required this.isDark,
    required this.reduceMotion,
    required this.pressed,
    required this.dragging,
    required this.focused,
  });

  final ColorScheme colors;
  final bool isDark;
  final bool reduceMotion;
  final bool pressed;
  final bool dragging;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final duration = reduceMotion
        ? Duration.zero
        : (pressed || dragging)
            ? _NotchStyle.pressDuration
            : _NotchStyle.releaseDuration;

    // One tween drives the shell, icon, and grip together.
    // dx = press progress; dy = drag progress.
    return TweenAnimationBuilder<Offset>(
      tween: Tween<Offset>(
        begin: Offset.zero,
        end: Offset(pressed ? 1.0 : 0.0, dragging ? 1.0 : 0.0),
      ),
      duration: duration,
      curve: Curves.easeOutCubic,

      // Reuse the painted geometry while the animation runs.
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _VolumeNotchPainter(
            colors: colors,
            isDark: isDark,
            focused: focused,
          ),
          child: const SizedBox.expand(),
        ),
      ),
      builder: (context, motion, body) {
        final press = motion.dx;
        final drag = motion.dy;
        final active = math.max(press, drag);

        final scaleX = reduceMotion
            ? 1.0
            : 1.0 +
                (_NotchStyle.pressedScale - 1.0) * press +
                (_NotchStyle.draggingScale - 1.0) * drag;

        final iconColor = Color.lerp(
          colors.onSurface,
          colors.primary,
          focused ? .72 : active * .72,
        )!;

        final gripColor = Color.lerp(
          colors.onSurfaceVariant.withValues(alpha: isDark ? .44 : .38),
          colors.primary.withValues(alpha: .92),
          focused ? 1.0 : math.max(drag, press * .5),
        )!;

        return Transform.scale(
          scaleX: scaleX,
          scaleY: 1.0,
          alignment: Alignment.centerRight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              body!,
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: _NotchStyle.iconCenterFromEdge * 2,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: 28,
                      height: 46,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Transform.scale(
                            scale: reduceMotion ? 1.0 : 1.0 - press * .08,
                            child: Icon(
                              Icons.volume_up_rounded,
                              size: _NotchStyle.iconSize,
                              color: iconColor,
                              textDirection: TextDirection.ltr,
                            ),
                          ),
                          Transform.translate(
                            offset: const Offset(
                              0,
                              _NotchStyle.iconSize / 2 +
                                  _NotchStyle.indicatorSpacing +
                                  _NotchStyle.indicatorHeight / 2,
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: gripColor,
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(10),
                                ),
                              ),
                              child: SizedBox(
                                width: _NotchStyle.indicatorWidth + drag * 3,
                                height: _NotchStyle.indicatorHeight,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _VolumeNotchPath {
  const _VolumeNotchPath._();

  static Path create(Size size) {
    final right = size.width;
    final height = size.height;
    final centerY = height / 2;

    final depth = math.min(_NotchStyle.depth, right);
    final shoulderHeight = math.min(
      _NotchStyle.shoulderHeight,
      centerY * .85,
    );
    final shoulderWidth = math.min(
      _NotchStyle.shoulderWidth,
      depth * .85,
    );

    final left = right - depth;
    final shoulderX = right - shoulderWidth;

    final bodyControlX = (depth - shoulderWidth) * _NotchStyle.roundness;
    final bodyControlY =
        (centerY - shoulderHeight) * _NotchStyle.roundness;

    final edgeControlX = shoulderWidth * _NotchStyle.edgeCurve;
    final edgeControlY = shoulderHeight * _NotchStyle.edgeCurve;
    final lowerShoulder = height - shoulderHeight;

    // Fill implicitly closes the path. The stroke stays open, so there is
    // no visible straight border against the screen edge.
    return Path()
      ..moveTo(right, 0)
      ..cubicTo(
        right,
        edgeControlY,
        shoulderX + edgeControlX,
        shoulderHeight,
        shoulderX,
        shoulderHeight,
      )
      ..cubicTo(
        shoulderX - bodyControlX,
        shoulderHeight,
        left,
        centerY - bodyControlY,
        left,
        centerY,
      )
      ..cubicTo(
        left,
        centerY + bodyControlY,
        shoulderX - bodyControlX,
        lowerShoulder,
        shoulderX,
        lowerShoulder,
      )
      ..cubicTo(
        shoulderX + edgeControlX,
        lowerShoulder,
        right,
        height - edgeControlY,
        right,
        height,
      );
  }
}

class _VolumeNotchPainter extends CustomPainter {
  const _VolumeNotchPainter({
    required this.colors,
    required this.isDark,
    required this.focused,
  });

  final ColorScheme colors;
  final bool isDark;
  final bool focused;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final path = _VolumeNotchPath.create(size);
    final top = Offset(size.width / 2, 0);
    final bottom = Offset(size.width / 2, size.height);
    final opacity = isDark ? _NotchStyle.darkOpacity : _NotchStyle.lightOpacity;

    final topColor = Color.alphaBlend(
      colors.primary.withValues(alpha: isDark ? .12 : .07),
      colors.surfaceContainerHighest,
    );
    final bottomColor = Color.alphaBlend(
      colors.primary.withValues(alpha: isDark ? .05 : .035),
      colors.surfaceContainerLow,
    );

    final fill = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..shader = ui.Gradient.linear(
        top,
        bottom,
        [
          topColor.withValues(alpha: opacity),
          colors.surfaceContainer.withValues(alpha: opacity),
          bottomColor.withValues(alpha: opacity),
        ],
        const [0.0, .48, 1.0],
      );

    final rimColor = focused ? colors.primary : colors.outline;
    final reflection = focused
        ? colors.primary
        : Color.lerp(colors.outline, colors.onSurface, .32)!;

    final rim = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeWidth = _NotchStyle.borderWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = ui.Gradient.linear(
        top,
        bottom,
        [
          rimColor.withValues(alpha: 0),
          reflection.withValues(alpha: focused ? .95 : (isDark ? .48 : .37)),
          rimColor.withValues(alpha: focused ? .85 : (isDark ? .34 : .29)),
          rimColor.withValues(alpha: focused ? .62 : .19),
          rimColor.withValues(alpha: 0),
        ],
        const [0.0, .22, .51, .82, 1.0],
      );

    canvas.drawPath(path, fill);
    canvas.drawPath(path, rim);
  }

  @override
  bool shouldRepaint(covariant _VolumeNotchPainter oldDelegate) {
    return oldDelegate.colors != colors ||
        oldDelegate.isDark != isDark ||
        oldDelegate.focused != focused;
  }
}

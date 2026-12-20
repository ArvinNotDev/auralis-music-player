import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/strings.dart';

const MethodChannel _systemVolumeChannel = MethodChannel(
  'dev.auralis.auralis/system_volume',
);

final ValueNotifier<double> _systemVolumeOffset =
    ValueNotifier<double>(0);

// ═══════════════════════════════════════════════════════════
//                     NOTCH SETTINGS
// ═══════════════════════════════════════════════════════════
//
// تمام تنظیمات ظاهری ناچ از این قسمت قابل تغییر هستند.
//
// ═══════════════════════════════════════════════════════════

class _NotchStyle {
  const _NotchStyle._();

  // ─────────────────────────────────────────────
  // Size
  // ─────────────────────────────────────────────

  /// Width of the invisible touch area.
  static const double touchWidth = 52;

  /// Total height of the notch.
  static const double height = 86;

  /// How far the notch extends into the screen.
  static const double depth = 39;

  // ─────────────────────────────────────────────
  // U Shape
  // ─────────────────────────────────────────────

  /// Height of the upper and lower transitions.
  static const double shoulderHeight = 14;

  /// Width of the curved connection to the screen edge.
  static const double shoulderWidth = 12;

  /// Roundness of the outer U-shaped body.
  /// Recommended range: 0.35 - 0.85
  static const double roundness = .60;

  /// Smoothness of the connection to the screen edge.
  /// Recommended range: 0.20 - 0.85
  static const double edgeCurve = .55;

  // ─────────────────────────────────────────────
  // Position
  // ─────────────────────────────────────────────

  /// Initial distance from the bottom.
  static const double bottomSpacing = 96;

  /// Minimum distance from the top while dragging.
  static const double topSpacing = 16;

  /// Minimum distance from the bottom while dragging.
  static const double minBottomSpacing = 16;

  // ─────────────────────────────────────────────
  // Background
  // ─────────────────────────────────────────────

  /// 0.0 = Completely transparent
  /// 1.0 = Completely opaque
  static const double darkOpacity = .78;
  static const double lightOpacity = .80;

  /// Background colors.
  static const Color darkTop = Color(0xFF303033);
  static const Color darkCenter = Color(0xFF252528);
  static const Color darkBottom = Color(0xFF202023);

  static const Color lightTop = Color(0xFFFCFCFD);
  static const Color lightCenter = Color(0xFFF5F5F7);
  static const Color lightBottom = Color(0xFFEDEDF0);

  // ─────────────────────────────────────────────
  // Border
  // ─────────────────────────────────────────────

  static const double borderWidth = .8;

  static const double darkBorderOpacity = .17;
  static const double lightBorderOpacity = .11;

  /// Subtle reflection on the upper curve.
  static const double highlightOpacity = .12;

  // ─────────────────────────────────────────────
  // Icon
  // ─────────────────────────────────────────────

  static const double iconSize = 18;

  /// Distance of the icon center from the right edge.
  static const double iconCenterFromEdge = 18;

  static const double iconVerticalOffset = 0;

  static const double darkIconOpacity = .91;
  static const double lightIconOpacity = .84;

  // ─────────────────────────────────────────────
  // Drag indicator
  // ─────────────────────────────────────────────

  static const bool showIndicator = true;

  static const double indicatorWidth = 10;
  static const double indicatorHeight = 2;
  static const double indicatorSpacing = 5;

  static const double indicatorOpacity = .32;

  // ─────────────────────────────────────────────
  // Animation
  // ─────────────────────────────────────────────

  static const double pressedScale = .92;
  static const double draggingScale = 1.035;

  static const int pressDuration = 110;
  static const int releaseDuration = 260;
}

// ═══════════════════════════════════════════════════════════
//                  SYSTEM VOLUME BUTTON
// ═══════════════════════════════════════════════════════════

class SystemVolumeButton extends StatefulWidget {
  const SystemVolumeButton({super.key});

  @override
  State<SystemVolumeButton> createState() =>
      _SystemVolumeButtonState();
}

class _SystemVolumeButtonState extends State<SystemVolumeButton> {
  bool _opening = false;
  bool _pressed = false;
  bool _dragging = false;

  // ─────────────────────────────────────────────
  // Native volume controls
  // ─────────────────────────────────────────────

  Future<void> _showSystemVolume() async {
    if (_opening || _dragging) return;

    _opening = true;

    try {
      await _systemVolumeChannel.invokeMethod<bool>(
        'showSystemVolumeUi',
      );
    } on PlatformException catch (error) {
      debugPrint(
        'Could not show Android volume controls: '
        '${error.message}',
      );
    } on MissingPluginException {
      debugPrint(
        'Android system-volume bridge is unavailable.',
      );
    } finally {
      _opening = false;
    }
  }

  // ─────────────────────────────────────────────
  // Interaction state
  // ─────────────────────────────────────────────

  void _setPressed(bool value) {
    if (!mounted || _pressed == value) return;

    setState(() {
      _pressed = value;
    });
  }

  void _setDragging(bool value) {
    if (!mounted || _dragging == value) return;

    setState(() {
      _dragging = value;
      _pressed = false;
    });
  }

  // ─────────────────────────────────────────────
  // Layout
  // ─────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    final isDark =
        Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      width: _NotchStyle.touchWidth,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availableHeight = constraints.hasBoundedHeight
              ? constraints.maxHeight
              : _NotchStyle.height;

          final travel = math.max(
            0.0,
            availableHeight - _NotchStyle.height,
          );

          final minPosition = math.min(
            _NotchStyle.topSpacing,
            travel,
          );

          final maxPosition = math.max(
            minPosition,
            travel - _NotchStyle.minBottomSpacing,
          );

          final initialPosition =
              (travel - _NotchStyle.bottomSpacing)
                  .clamp(minPosition, maxPosition)
                  .toDouble();

          double clampPosition(double value) {
            return value
                .clamp(minPosition, maxPosition)
                .toDouble();
          }

          return ValueListenableBuilder<double>(
            valueListenable: _systemVolumeOffset,
            builder: (context, offset, child) {
              final position = clampPosition(
                initialPosition + offset,
              );

              return Align(
                alignment: Alignment.topRight,
                child: Transform.translate(
                  offset: Offset(0, position),
                  child: Semantics(
                    button: true,
                    label: context.t(
                      'Open system volume controls',
                    ),
                    onTap: _showSystemVolume,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,

                      // ───────────────────────────
                      // Tap
                      // ───────────────────────────

                      onTap: _showSystemVolume,

                      onTapDown: (_) {
                        _setPressed(true);
                      },

                      onTapUp: (_) {
                        _setPressed(false);
                      },

                      onTapCancel: () {
                        _setPressed(false);
                      },

                      // ───────────────────────────
                      // Vertical dragging
                      // ───────────────────────────

                      onVerticalDragStart: (_) {
                        _setDragging(true);
                      },

                      onVerticalDragUpdate: (details) {
                        if (travel <= 0) return;

                        final currentPosition = clampPosition(
                          initialPosition +
                              _systemVolumeOffset.value,
                        );

                        final nextPosition = clampPosition(
                          currentPosition + details.delta.dy,
                        );

                        _systemVolumeOffset.value =
                            nextPosition - initialPosition;
                      },

                      onVerticalDragEnd: (_) {
                        _setDragging(false);
                      },

                      onVerticalDragCancel: () {
                        _setDragging(false);
                      },

                      child: _buildNotch(
                        isDark: isDark,
                        reducedMotion: reducedMotion,
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  // ─────────────────────────────────────────────
  // Notch appearance
  // ─────────────────────────────────────────────

  Widget _buildNotch({
    required bool isDark,
    required bool reducedMotion,
  }) {
    final active = _pressed || _dragging;

    final duration = reducedMotion
        ? Duration.zero
        : Duration(
            milliseconds: active
                ? _NotchStyle.pressDuration
                : _NotchStyle.releaseDuration,
          );

    final scale = reducedMotion
        ? 1.0
        : _pressed
            ? _NotchStyle.pressedScale
            : _dragging
                ? _NotchStyle.draggingScale
                : 1.0;

    return SizedBox(
      width: _NotchStyle.touchWidth,
      height: _NotchStyle.height,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(
          begin: 1,
          end: scale,
        ),
        duration: duration,
        curve: Curves.easeOutCubic,
        builder: (context, currentScale, child) {
          return Transform.scale(
            scaleX: currentScale,
            scaleY: 1,
            alignment: Alignment.centerRight,
            child: child,
          );
        },
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(
            begin: 0,
            end: active ? 1 : 0,
          ),
          duration: duration,
          curve: Curves.easeOutCubic,
          builder: (context, interaction, child) {
            return CustomPaint(
              painter: _VolumeNotchPainter(
                isDark: isDark,
                interaction: interaction,
              ),
              child: child,
            );
          },
          child: _buildContent(
            isDark: isDark,
            reducedMotion: reducedMotion,
            duration: duration,
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────
  // Icon and drag indicator
  // ─────────────────────────────────────────────

  Widget _buildContent({
    required bool isDark,
    required bool reducedMotion,
    required Duration duration,
  }) {
    final iconColor = isDark
        ? Colors.white.withValues(
            alpha: _NotchStyle.darkIconOpacity,
          )
        : const Color(0xFF1C1C1E).withValues(
            alpha: _NotchStyle.lightIconOpacity,
          );

    final indicatorColor = isDark
        ? Colors.white.withValues(
            alpha: _dragging
                ? .60
                : _NotchStyle.indicatorOpacity,
          )
        : Colors.black.withValues(
            alpha: _dragging
                ? .45
                : _NotchStyle.indicatorOpacity * .75,
          );

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: _NotchStyle.iconCenterFromEdge * 2,
          child: Center(
            child: Transform.translate(
              offset: const Offset(
                0,
                _NotchStyle.iconVerticalOffset,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Volume icon
                  AnimatedScale(
                    scale: _pressed && !reducedMotion
                        ? .92
                        : 1,
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.volume_up_rounded,
                      size: _NotchStyle.iconSize,
                      color: iconColor,
                      textDirection: TextDirection.ltr,
                    ),
                  ),

                  // Small drag handle
                  if (_NotchStyle.showIndicator) ...[
                    const SizedBox(
                      height: _NotchStyle.indicatorSpacing,
                    ),
                    AnimatedContainer(
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      width: _dragging
                          ? _NotchStyle.indicatorWidth + 3
                          : _NotchStyle.indicatorWidth,
                      height: _NotchStyle.indicatorHeight,
                      decoration: BoxDecoration(
                        color: indicatorColor,
                        borderRadius:
                            BorderRadius.circular(10),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════
//                        U SHAPE PATH
// ═══════════════════════════════════════════════════════════
//
// Creates a smooth, symmetrical U-shaped notch attached
// directly to the right edge of the screen.
//
// The open path is used for the outer border.
// The closed path is used for the background.
//
// ═══════════════════════════════════════════════════════════

class _VolumeNotchPath {
  const _VolumeNotchPath._();

  static Path create(
    Size size, {
    bool close = true,
  }) {
    final right = size.width;
    final height = size.height;
    final centerY = height / 2;

    final depth = _NotchStyle.depth
        .clamp(0.0, size.width)
        .toDouble();

    final shoulderHeight = _NotchStyle.shoulderHeight
        .clamp(0.0, centerY * .85)
        .toDouble();

    final shoulderWidth = _NotchStyle.shoulderWidth
        .clamp(0.0, depth * .85)
        .toDouble();

    final roundness = _NotchStyle.roundness
        .clamp(.05, 1.0)
        .toDouble();

    final edgeCurve = _NotchStyle.edgeCurve
        .clamp(.05, .95)
        .toDouble();

    final bodyWidth = depth - shoulderWidth;
    final bodyHeight = centerY - shoulderHeight;

    final left = right - depth;
    final shoulderX = right - shoulderWidth;

    final bodyControlX = bodyWidth * roundness;
    final bodyControlY = bodyHeight * roundness;

    final shoulderControlX = shoulderWidth * edgeCurve;
    final shoulderControlY = shoulderHeight * edgeCurve;

    final path = Path();

    // ───────────────────────────────────────────
    // Start at the top-right screen edge.
    // ───────────────────────────────────────────

    path.moveTo(right, 0);

    // ───────────────────────────────────────────
    // Upper screen-edge transition.
    // ───────────────────────────────────────────

    path.cubicTo(
      right,
      shoulderControlY,
      shoulderX + shoulderControlX,
      shoulderHeight,
      shoulderX,
      shoulderHeight,
    );

    // ───────────────────────────────────────────
    // Upper half of the U.
    // ───────────────────────────────────────────

    path.cubicTo(
      shoulderX - bodyControlX,
      shoulderHeight,
      left,
      centerY - bodyControlY,
      left,
      centerY,
    );

    // ───────────────────────────────────────────
    // Lower half of the U.
    // ───────────────────────────────────────────

    path.cubicTo(
      left,
      centerY + bodyControlY,
      shoulderX - bodyControlX,
      height - shoulderHeight,
      shoulderX,
      height - shoulderHeight,
    );

    // ───────────────────────────────────────────
    // Lower screen-edge transition.
    // ───────────────────────────────────────────

    path.cubicTo(
      shoulderX + shoulderControlX,
      height - shoulderHeight,
      right,
      height - shoulderControlY,
      right,
      height,
    );

    if (close) {
      path.close();
    }

    return path;
  }
}

// ═══════════════════════════════════════════════════════════
//                      NOTCH PAINTER
// ═══════════════════════════════════════════════════════════
//
// Semi-transparent background.
// No BackdropFilter.
// No background blur.
// No heavy shadows.
//
// ═══════════════════════════════════════════════════════════

class _VolumeNotchPainter extends CustomPainter {
  const _VolumeNotchPainter({
    required this.isDark,
    required this.interaction,
  });

  final bool isDark;
  final double interaction;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final backgroundPath = _VolumeNotchPath.create(size);

    final borderPath = _VolumeNotchPath.create(
      size,
      close: false,
    );

    final rect = Offset.zero & size;

    final baseOpacity = isDark
        ? _NotchStyle.darkOpacity
        : _NotchStyle.lightOpacity;

    final opacity = (baseOpacity + interaction * .09)
        .clamp(0.0, 1.0)
        .toDouble();

    final topColor = isDark
        ? _NotchStyle.darkTop
        : _NotchStyle.lightTop;

    final centerColor = isDark
        ? _NotchStyle.darkCenter
        : _NotchStyle.lightCenter;

    final bottomColor = isDark
        ? _NotchStyle.darkBottom
        : _NotchStyle.lightBottom;

    // ───────────────────────────────────────────
    // Background
    // ───────────────────────────────────────────

    final backgroundPaint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..shader = ui.Gradient.linear(
        rect.topCenter,
        rect.bottomCenter,
        [
          topColor.withValues(
            alpha: (opacity + .025)
                .clamp(0.0, 1.0)
                .toDouble(),
          ),
          centerColor.withValues(
            alpha: opacity,
          ),
          bottomColor.withValues(
            alpha: (opacity + .015)
                .clamp(0.0, 1.0)
                .toDouble(),
          ),
        ],
        const [
          0,
          .48,
          1,
        ],
      );

    canvas.drawPath(
      backgroundPath,
      backgroundPaint,
    );

    // ───────────────────────────────────────────
    // Interaction tint
    // ───────────────────────────────────────────

    if (interaction > 0) {
      final interactionPaint = Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.fill
        ..color = isDark
            ? Colors.white.withValues(
                alpha: interaction * .055,
              )
            : Colors.black.withValues(
                alpha: interaction * .035,
              );

      canvas.drawPath(
        backgroundPath,
        interactionPaint,
      );
    }

    // ───────────────────────────────────────────
    // Delicate outer border
    // ───────────────────────────────────────────

    final borderOpacity = isDark
        ? _NotchStyle.darkBorderOpacity
        : _NotchStyle.lightBorderOpacity;

    final borderColor = isDark
        ? Colors.white
        : const Color(0xFF3A3A3C);

    final borderPaint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeWidth = _NotchStyle.borderWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = ui.Gradient.linear(
        rect.topRight,
        rect.bottomRight,
        [
          borderColor.withValues(alpha: 0),
          borderColor.withValues(
            alpha: (borderOpacity * 1.25)
                .clamp(0.0, 1.0)
                .toDouble(),
          ),
          borderColor.withValues(
            alpha: borderOpacity,
          ),
          borderColor.withValues(
            alpha: borderOpacity * .68,
          ),
          borderColor.withValues(alpha: 0),
        ],
        const [
          0,
          .20,
          .50,
          .80,
          1,
        ],
      );

    canvas.drawPath(
      borderPath,
      borderPaint,
    );

    // ───────────────────────────────────────────
    // Subtle upper-edge reflection
    // ───────────────────────────────────────────

    if (_NotchStyle.highlightOpacity > 0) {
      final highlightPaint = Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = .65
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.center,
          [
            Colors.transparent,
            Colors.white.withValues(
              alpha: isDark
                  ? _NotchStyle.highlightOpacity
                  : .38,
            ),
            Colors.transparent,
          ],
          const [
            0,
            .42,
            1,
          ],
        );

      canvas.save();

      canvas.clipRect(
        Rect.fromLTWH(
          0,
          0,
          size.width,
          size.height / 2,
        ),
      );

      canvas.drawPath(
        borderPath,
        highlightPaint,
      );

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(
    covariant _VolumeNotchPainter oldDelegate,
  ) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.interaction != interaction;
  }
}

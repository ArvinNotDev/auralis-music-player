import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/strings.dart';

const MethodChannel _systemVolumeChannel = MethodChannel(
  'dev.auralis.auralis/system_volume',
);

/// Stores the vertical displacement while the app is running.
final ValueNotifier<double> _systemVolumeOffset =
    ValueNotifier<double>(0);

class SystemVolumeButton extends StatefulWidget {
  const SystemVolumeButton({super.key});

  @override
  State<SystemVolumeButton> createState() =>
      _SystemVolumeButtonState();
}

class _SystemVolumeButtonState extends State<SystemVolumeButton> {
  // ─────────────────────────────────────────────
  // Appearance
  // ─────────────────────────────────────────────

  static const double _width = 52;
  static const double _height = 72;

  static const double _buttonWidth = 36;
  static const double _buttonHeight = 56;

  static const double _cornerRadius = 18;
  static const double _iconSize = 18;

  static const double _edgeSpacing = 6;
  static const double _bottomSpacing = 88;
  static const double _topSpacing = 12;

  // ─────────────────────────────────────────────
  // State
  // ─────────────────────────────────────────────

  bool _opening = false;
  bool _pressed = false;
  bool _dragging = false;

  // ─────────────────────────────────────────────
  // Native Android volume controls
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
  // Interaction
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

    return SizedBox(
      width: _width,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availableHeight = constraints.hasBoundedHeight
              ? constraints.maxHeight
              : _height;

          final travel = math.max(
            0.0,
            availableHeight - _height,
          );

          final minPosition = math.min(
            _topSpacing,
            travel,
          );

          final maxPosition = math.max(
            minPosition,
            travel - 8.0,
          );

          final initialPosition = (travel - _bottomSpacing)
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
                alignment: AlignmentDirectional.topEnd,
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

                      // Tap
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

                      // Vertical dragging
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

                      child: SizedBox(
                        width: _width,
                        height: _height,
                        child: Align(
                          alignment:
                              AlignmentDirectional.centerEnd,
                          child: Padding(
                            padding:
                                const EdgeInsetsDirectional.only(
                              end: _edgeSpacing,
                            ),
                            child: _buildVolumeButton(
                              context,
                              reducedMotion,
                            ),
                          ),
                        ),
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
  // Apple-inspired volume button
  // ─────────────────────────────────────────────

  Widget _buildVolumeButton(
    BuildContext context,
    bool reducedMotion,
  ) {
    final isDark =
        Theme.of(context).brightness == Brightness.dark;

    final active = _pressed || _dragging;

    final duration = reducedMotion
        ? Duration.zero
        : Duration(
            milliseconds: active ? 110 : 260,
          );

    // ───────────────────────────────────────────
    // Background colors
    // Almost opaque, without any backdrop blur.
    // ───────────────────────────────────────────

    final backgroundTop = isDark
        ? const Color(0xF529292C)
        : const Color(0xF8FFFFFF);

    final backgroundBottom = isDark
        ? const Color(0xF51D1D20)
        : const Color(0xF5F2F2F5);

    final pressedBackgroundTop = isDark
        ? const Color(0xFA353538)
        : const Color(0xFAF0F0F3);

    final pressedBackgroundBottom = isDark
        ? const Color(0xFA29292C)
        : const Color(0xFAE8E8ED);

    // ───────────────────────────────────────────
    // Border
    // ───────────────────────────────────────────

    final borderColor = isDark
        ? Colors.white.withValues(
            alpha: active ? .19 : .115,
          )
        : Colors.black.withValues(
            alpha: active ? .105 : .065,
          );

    // ───────────────────────────────────────────
    // Icon
    // ───────────────────────────────────────────

    final iconColor = isDark
        ? const Color(0xFFE5E5EA)
        : const Color(0xFF3A3A3C);

    // ───────────────────────────────────────────
    // Drag indicator
    // ───────────────────────────────────────────

    final indicatorColor = isDark
        ? Colors.white.withValues(
            alpha: _dragging ? .65 : .26,
          )
        : Colors.black.withValues(
            alpha: _dragging ? .42 : .20,
          );

    return AnimatedScale(
      scale: reducedMotion
          ? 1
          : _pressed
              ? .93
              : _dragging
                  ? 1.045
                  : 1,
      duration: duration,
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOutCubic,
        width: _buttonWidth,
        height: _buttonHeight,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(
            _cornerRadius,
          ),

          // Subtle solid-looking gradient.
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              active
                  ? pressedBackgroundTop
                  : backgroundTop,
              active
                  ? pressedBackgroundBottom
                  : backgroundBottom,
            ],
          ),

          // Thin and delicate outline.
          border: Border.all(
            color: borderColor,
            width: .7,
          ),

          // Soft exterior shadow only.
          // Does not blur the content behind the button.
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: isDark
                    ? (_dragging ? .28 : .18)
                    : (_dragging ? .12 : .065),
              ),
              blurRadius: _dragging ? 12 : 8,
              offset: Offset(
                0,
                _dragging ? 4 : 2,
              ),
              spreadRadius: -2,
            ),
            BoxShadow(
              color: Colors.black.withValues(
                alpha: isDark ? .10 : .035,
              ),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // ───────────────────────────────────
            // Delicate top-edge highlight
            // ───────────────────────────────────

            Positioned(
              top: .8,
              left: 8,
              right: 8,
              child: IgnorePointer(
                child: Container(
                  height: .7,
                  decoration: BoxDecoration(
                    borderRadius:
                        BorderRadius.circular(10),
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.white.withValues(
                          alpha: isDark ? .15 : .85,
                        ),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // ───────────────────────────────────
            // Main content
            // ───────────────────────────────────

            Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 2),

                // Volume icon
                AnimatedScale(
                  scale: _pressed && !reducedMotion
                      ? .93
                      : 1,
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    Icons.volume_up_rounded,
                    size: _iconSize,
                    color: iconColor,
                  ),
                ),

                const SizedBox(height: 6),

                // Small drag handle
                AnimatedContainer(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  width: _dragging ? 13 : 10,
                  height: 2,
                  decoration: BoxDecoration(
                    color: indicatorColor,
                    borderRadius:
                        BorderRadius.circular(10),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

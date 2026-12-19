import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/strings.dart';

const MethodChannel _systemVolumeChannel = MethodChannel(
  'dev.auralis.auralis/system_volume',
);

final ValueNotifier<double> _systemVolumeOffset = ValueNotifier<double>(0);

class SystemVolumeButton extends StatefulWidget {
  const SystemVolumeButton({super.key});

  @override
  State<SystemVolumeButton> createState() => _SystemVolumeButtonState();
}

class _SystemVolumeButtonState extends State<SystemVolumeButton> {
  static const double _width = 72;
  static const double _height = 116;
  bool _opening = false;
  bool _pressed = false;

  Future<void> _showSystemVolume() async {
    if (_opening) return;
    _opening = true;
    try {
      await _systemVolumeChannel.invokeMethod<bool>('showSystemVolumeUi');
    } on PlatformException catch (error) {
      debugPrint('Could not show Android volume controls: ${error.message}');
    } on MissingPluginException {
      debugPrint('Android system-volume bridge is unavailable.');
    } finally {
      _opening = false;
    }
  }

  void _setPressed(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;

    return SizedBox(
      width: _width,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final limit = constraints.hasBoundedHeight
              ? math.max(0.0, (constraints.maxHeight - _height) / 2)
              : 0.0;
          double clampOffset(double value) =>
              value.clamp(-limit, limit).toDouble();

          return ValueListenableBuilder<double>(
            valueListenable: _systemVolumeOffset,
            builder: (context, offset, _) => Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Transform.translate(
                offset: Offset(0, clampOffset(offset)),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragUpdate: (details) {
                    if (limit == 0) return;
                    _systemVolumeOffset.value = clampOffset(
                      clampOffset(_systemVolumeOffset.value) + details.delta.dy,
                    );
                  },
                  child: Semantics(
                    button: true,
                    label: context.t('Open system volume controls'),
                    onTap: _showSystemVolume,
                    child: ClipPath(
                      clipper: _StickyNotchClipper(rtl: rtl),
                      child: Stack(
                        fit: StackFit.passthrough,
                        children: [
                          BackdropFilter(
                            filter: ui.ImageFilter.blur(
                              sigmaX: 9,
                              sigmaY: 9,
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    colors.surface.withValues(alpha: .42),
                                    colors.primary.withValues(alpha: .18),
                                    colors.surface.withValues(alpha: .30),
                                  ],
                                  stops: const [0, .48, 1],
                                ),
                              ),
                              child: SizedBox(
                                width: _width,
                                height: _height,
                              ),
                            ),
                          ),
                          CustomPaint(
                            painter: _StickyNotchPainter(
                              primary: colors.primary,
                              surface: colors.surface,
                              shadow: colors.shadow,
                              light: colors.brightness == Brightness.light,
                              rtl: rtl,
                            ),
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                onTap: _showSystemVolume,
                                onHighlightChanged: _setPressed,
                                splashFactory: NoSplash.splashFactory,
                                highlightColor: Colors.transparent,
                                child: SizedBox(
                                  width: _width,
                                  height: _height,
                                  child: Center(
                                    child: Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        end: 5,
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          AnimatedScale(
                                            scale: _pressed && !reducedMotion
                                                ? .90
                                                : 1,
                                            duration: Duration(
                                              milliseconds:
                                                  _pressed ? 100 : 210,
                                            ),
                                            curve: Curves.easeOutCubic,
                                            child: Icon(
                                              Icons.volume_up_rounded,
                                              size: 25,
                                              color: colors.onSurface,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Container(
                                            width: 16,
                                            height: 2.5,
                                            decoration: BoxDecoration(
                                              color: colors.onSurfaceVariant
                                                  .withValues(alpha: .48),
                                              borderRadius:
                                                  BorderRadius.circular(4),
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
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StickyNotchClipper extends CustomClipper<Path> {
  const _StickyNotchClipper({required this.rtl});

  final bool rtl;

  @override
  Path getClip(Size size) {
    final width = size.width;
    final height = size.height;
    final edge = rtl ? 0.0 : width;
    final sign = rtl ? 1.0 : -1.0;
    final point = (double x, double y) => Offset(edge + sign * x, y);
    final path = Path()
      ..moveTo(edge, 0)
      ..lineTo(edge, height)
      ..cubicTo(
        point(7, height).dx,
        height,
        point(8, height - 15).dx,
        height - 15,
        point(25, height - 20).dx,
        height - 20,
      )
      ..cubicTo(
        point(55, height - 24).dx,
        height - 24,
        point(62, height * .69).dx,
        height * .69,
        point(62, height * .5).dx,
        height * .5,
      )
      ..cubicTo(
        point(62, height * .31).dx,
        height * .31,
        point(55, 24).dx,
        24,
        point(25, 20).dx,
        20,
      )
      ..cubicTo(
        point(8, 15).dx,
        15,
        point(7, 0).dx,
        0,
        edge,
        0,
      )
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant _StickyNotchClipper oldClipper) =>
      oldClipper.rtl != rtl;
}

class _StickyNotchPainter extends CustomPainter {
  const _StickyNotchPainter({
    required this.primary,
    required this.surface,
    required this.shadow,
    required this.light,
    required this.rtl,
  });

  final Color primary;
  final Color surface;
  final Color shadow;
  final bool light;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _StickyNotchClipper(rtl: rtl).getClip(size);
    final rect = Offset.zero & size;

    canvas.drawPath(
      path,
      Paint()
        ..color = shadow.withValues(alpha: light ? .13 : .30)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..shader = ui.Gradient.linear(
          rect.topRight,
          rect.bottomLeft,
          [
            Colors.white.withValues(alpha: light ? .76 : .48),
            primary.withValues(alpha: light ? .30 : .40),
            Colors.white.withValues(alpha: light ? .38 : .20),
          ],
          const [0, .53, 1],
        ),
    );

    final direction = rtl ? 1.0 : -1.0;
    final edge = rtl ? 0.0 : size.width;
    final highlight = Path()
      ..moveTo(edge + direction * 4, 7)
      ..cubicTo(
        edge + direction * 17,
        9,
        edge + direction * 19,
        23,
        edge + direction * 42,
        27,
      );
    canvas.drawPath(
      highlight,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.25
        ..color = Colors.white.withValues(alpha: light ? .42 : .22),
    );
  }

  @override
  bool shouldRepaint(covariant _StickyNotchPainter oldDelegate) =>
      oldDelegate.primary != primary ||
      oldDelegate.surface != surface ||
      oldDelegate.shadow != shadow ||
      oldDelegate.light != light ||
      oldDelegate.rtl != rtl;
}

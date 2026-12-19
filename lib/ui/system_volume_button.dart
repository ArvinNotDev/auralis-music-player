import 'dart:math' as math;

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
  static const double _height = 76;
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
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final button = Tooltip(
      message: context.t('System volume'),
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: context.t('Open system volume controls'),
        onTap: _showSystemVolume,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            excludeFromSemantics: true,
            onTap: _showSystemVolume,
            onHighlightChanged: _setPressed,
            customBorder: const StadiumBorder(),
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            focusColor: colors.primary.withValues(alpha: .20),
            child: SizedBox(
              width: 50,
              height: _height,
              child: Center(
                child: AnimatedScale(
                  scale: _pressed && !reduceMotion ? .94 : 1,
                  duration: Duration(milliseconds: _pressed ? 85 : 190),
                  curve: Curves.easeOutCubic,
                  child: _VolumeCapsule(pressed: _pressed),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return SizedBox(
      width: 50,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final limit = constraints.hasBoundedHeight
              ? math.max(0.0, (constraints.maxHeight - _height) / 2)
              : 0.0;
          double bound(double y) => y.clamp(-limit, limit).toDouble();

          return Align(
            alignment: AlignmentDirectional.centerEnd,
            child: ValueListenableBuilder<double>(
              valueListenable: _systemVolumeOffset,
              builder: (context, offset, child) => Transform.translate(
                offset: Offset(0, bound(offset)),
                child: child,
              ),
              // Dragging changes only the translation, not the button tree.
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragUpdate: (details) {
                  if (limit == 0) return;
                  final y = bound(_systemVolumeOffset.value);
                  _systemVolumeOffset.value = bound(y + details.delta.dy);
                },
                child: button,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _VolumeCapsule extends StatelessWidget {
  const _VolumeCapsule({required this.pressed});

  final bool pressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    final base = Color.alphaBlend(
      colors.primary.withValues(alpha: light ? .045 : .08),
      colors.surfaceContainerHigh,
    );
    final ink = pressed ? colors.primary : colors.onSurface;

    return Container(
      width: 40,
      height: 66,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colors.onSurface.withValues(alpha: light ? .10 : .15),
          width: .8,
        ),
        gradient: LinearGradient(
          begin: const Alignment(-.55, -1),
          end: const Alignment(.55, 1),
          colors: [
            Color.alphaBlend(
              Colors.white.withValues(alpha: light ? .67 : .105),
              base,
            ),
            base,
            Color.alphaBlend(Colors.black.withValues(alpha: light ? .035 : .12), base),
          ],
          stops: const [0, .58, 1],
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.volume_up_rounded, size: 22, color: ink),
            const SizedBox(height: 7),
            Container(
              width: 13,
              height: 2.5,
              decoration: BoxDecoration(
                color: ink.withValues(alpha: pressed ? .52 : .26),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

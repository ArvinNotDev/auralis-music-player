import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/strings.dart';
import 'liquid_glass.dart';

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
  bool _opening = false;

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

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 50,
    child: LayoutBuilder(
      builder: (context, constraints) {
        const notchHeight = 88.0;
        final maxOffset = math.max(
          0.0,
          (constraints.maxHeight - notchHeight) / 2,
        );
        final radius = BorderRadiusDirectional.only(
          topStart: const Radius.circular(24),
          bottomStart: const Radius.circular(24),
        );

        return ValueListenableBuilder<double>(
          valueListenable: _systemVolumeOffset,
          builder: (context, offset, _) => Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Transform.translate(
              offset: Offset(
                0,
                offset.clamp(-maxOffset, maxOffset).toDouble(),
              ),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragUpdate: (details) {
                  _systemVolumeOffset.value =
                      (_systemVolumeOffset.value + details.delta.dy)
                          .clamp(-maxOffset, maxOffset)
                          .toDouble();
                },
                child: Tooltip(
                  message: context.t('System volume'),
                  child: Semantics(
                    button: true,
                    label: context.t('Open system volume controls'),
                    onTap: _showSystemVolume,
                    child: ClipRRect(
                      borderRadius: radius,
                      child: Glass(
                        radius: 0,
                        blur: true,
                        elevation: true,
                        blurSigma: 3,
                        child: Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            onTap: _showSystemVolume,
                            customBorder: RoundedRectangleBorder(
                              borderRadius: radius,
                            ),
                            child: SizedBox(
                              width: 50,
                              height: notchHeight,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Icon(
                                    Icons.volume_up_rounded,
                                    size: 23,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                  Align(
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: Container(
                                      width: 3,
                                      height: 20,
                                      margin: const EdgeInsetsDirectional.only(
                                        end: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant
                                            .withValues(alpha: .48),
                                        borderRadius: BorderRadius.circular(4),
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

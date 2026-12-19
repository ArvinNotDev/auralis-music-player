import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/strings.dart';

const MethodChannel _systemVolumeChannel = MethodChannel(
  'dev.auralis.auralis/system_volume',
);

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
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: context.t('System volume'),
      child: Semantics(
        button: true,
        label: context.t('Open system volume controls'),
        onTap: _showSystemVolume,
        child: Material(
          color: colors.surface.withValues(alpha: .94),
          elevation: 5,
          shadowColor: Colors.black.withValues(alpha: .28),
          shape: CircleBorder(
            side: BorderSide(
              color: colors.outlineVariant.withValues(alpha: .48),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: _showSystemVolume,
            child: SizedBox.square(
              dimension: 44,
              child: Icon(
                Icons.volume_up_rounded,
                size: 22,
                color: colors.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

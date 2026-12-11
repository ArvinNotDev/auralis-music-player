import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;

import '../app/glass_appearance.dart';
import '../app/strings.dart';
import '../music/app_controller.dart';
import 'components.dart';

Future<void> openAudioEffects(BuildContext context, AppController app) =>
    present<void>(context, _AudioEffectsPage(app: app));

class _AudioEffectsPage extends StatefulWidget {
  const _AudioEffectsPage({required this.app});
  final AppController app;

  @override
  State<_AudioEffectsPage> createState() => _AudioEffectsPageState();
}

class _AudioEffectsPageState extends State<_AudioEffectsPage> {
  AndroidEqualizerParameters? _parameters;
  Object? _error;
  List<double> _gains = const [];
  bool _loading = false;
  bool _isEnabled = false;
  bool _toggling = false;
  int? _session;
  int _loadRevision = 0;
  Timer? _preview;
  late final StreamSubscription<int?> _sessions;

  @override
  void initState() {
    super.initState();
    _isEnabled = widget.app.equalizerEnabled;
    final player = widget.app.playback.player;
    _session = player.androidAudioSessionId;
    if (_session != null) unawaited(_load());
    _sessions = player.androidAudioSessionIdStream.distinct().listen((session) {
      if (!mounted || _session == session) return;
      _preview?.cancel();
      setState(() {
        _session = session;
        _loadRevision++;
        _parameters = null;
        _error = null;
        _loading = false;
      });
      if (session != null) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _preview?.cancel();
    unawaited(_sessions.cancel());
    super.dispose();
  }

  Future<void> _load() async {
    if (_session == null || _loading) return;
    final revision = ++_loadRevision;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final parameters = await widget.app.playback.equalizerParameters.timeout(
        const Duration(seconds: 8),
      );
      if (!mounted || revision != _loadRevision) return;
      if (parameters.bands.isEmpty ||
          parameters.minDecibels >= parameters.maxDecibels) {
        throw StateError('This session has no adjustable bands.');
      }
      final saved = widget.app.equalizerGains;
      setState(() {
        _parameters = parameters;
        _gains = List.generate(
          parameters.bands.length,
          (index) => index < saved.length
              ? saved[index].clamp(
                  parameters.minDecibels,
                  parameters.maxDecibels,
                )
              : parameters.bands[index].gain,
        );
      });
    } on Object catch (error) {
      if (mounted && revision == _loadRevision) setState(() => _error = error);
    } finally {
      if (mounted && revision == _loadRevision)
        setState(() => _loading = false);
    }
  }

  Future<void> _preset(String preset) async {
    final parameters = _parameters;
    if (parameters == null) return;
    final shape = switch (preset) {
      'Bass' => const [4.0, 3.0, 0.0, -1.0, -2.0],
      'Vocals' => const [-2.0, 0.0, 3.0, 2.0, -1.0],
      'Treble' => const [-2.0, -1.0, 0.0, 2.0, 4.0],
      _ => const [0.0, 0.0, 0.0, 0.0, 0.0],
    };
    final gains = List.generate(parameters.bands.length, (index) {
      final sourceIndex = parameters.bands.length <= 1
          ? 2
          : (index * (shape.length - 1) / (parameters.bands.length - 1))
                .round();
      return shape[sourceIndex].clamp(
        parameters.minDecibels,
        parameters.maxDecibels,
      );
    });
    setState(() => _gains = gains);
    await _commit();
  }

  Future<void> _commit() async {
    _preview?.cancel();
    try {
      await widget.app.setEqualizerGains(List<double>.unmodifiable(_gains));
    } on Object {
      if (mounted)
        feedback(context, context.t('Audio effect could not be applied.'));
    }
  }

  void _previewBand(int index, double value) {
    setState(() => _gains[index] = value);
    if (_preview?.isActive == true) return;
    _preview = Timer(const Duration(milliseconds: 45), () async {
      try {
        await widget.app.playback.setEqualizerGains(
          List<double>.unmodifiable(_gains),
        );
      } on Object {
        // Surface the error once, when the user commits the adjustment.
      }
    });
  }

  Future<void> _enabled(bool value) async {
    setState(() => _toggling = true);
    try {
      await widget.app.setEqualizerEnabled(value);
      if (mounted) setState(() => _isEnabled = value);
    } on Object {
      if (mounted)
        feedback(context, context.t('Audio effect could not be applied.'));
    } finally {
      if (mounted) setState(() => _toggling = false);
    }
  }

  String _frequency(BuildContext context, double hertz) => hertz >= 1000
      ? '${context.digits((hertz / 1000).toStringAsFixed(hertz >= 10000 ? 0 : 1))} kHz'
      : '${context.digits(hertz.round())} Hz';

  @override
  Widget build(BuildContext context) => DetailPage(
    title: context.t('Audio effects'),
    child: ListView(
      padding: pageInsets,
      children: [
        if (_session == null)
          BlankState(
            icon: Icons.graphic_eq_rounded,
            title: context.t('Play a track to open the equalizer.'),
            detail: context.t(
              'Audio effects run on the Android player and your settings are saved on this device.',
            ),
          )
        else if (_loading)
          const Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          BlankState(
            icon: Icons.graphic_eq_rounded,
            title: context.t('Equalizer could not be opened.'),
            detail: context.t('Try again while a track is loaded.'),
            action: LiquidAction.icon(
              onPressed: _load,
              label: Text(context.t('Retry')),
              icon: const Icon(Icons.refresh_rounded),
              secondary: true,
            ),
          )
        else if (_parameters case final parameters?) ...[
          Glass(
            blur: false,
            elevation: false,
            child: AuralisGlassAppearance.isLiquid(context)
                ? MergeSemantics(
                    child: ListTile(
                      leading: Icon(
                        Icons.graphic_eq_rounded,
                        color: context.colors.primary,
                      ),
                      title: Text(context.t('Equalizer')),
                      subtitle: Text(
                        context.t(
                          'Adjust the sound of the currently playing music.',
                        ),
                        style: context.muted,
                      ),
                      trailing: liquid.GlassSwitch(
                        value: _isEnabled,
                        activeColor: context.colors.primary,
                        onChanged: _toggling ? null : _enabled,
                        semanticLabel: context.t('Equalizer'),
                      ),
                    ),
                  )
                : SwitchListTile.adaptive(
                    secondary: Icon(
                      Icons.graphic_eq_rounded,
                      color: context.colors.primary,
                    ),
                    title: Text(context.t('Equalizer')),
                    subtitle: Text(
                      context.t(
                        'Adjust the sound of the currently playing music.',
                      ),
                      style: context.muted,
                    ),
                    value: _isEnabled,
                    onChanged: _toggling ? null : _enabled,
                  ),
          ),
          const SizedBox(height: 16),
          SectionTitle(context.t('Presets')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in const ['Flat', 'Bass', 'Vocals', 'Treble'])
                LiquidAction.icon(
                  onPressed: () => _preset(preset),
                  label: Text(context.t(preset)),
                  icon: Icon(
                    preset == 'Bass'
                        ? Icons.graphic_eq_rounded
                        : preset == 'Vocals'
                        ? Icons.mic_none_rounded
                        : preset == 'Treble'
                        ? Icons.multitrack_audio_rounded
                        : Icons.tune_rounded,
                  ),
                  secondary: true,
                ),
            ],
          ),
          const SizedBox(height: 16),
          SectionTitle(context.t('Equalizer bands')),
          Glass(
            blur: false,
            elevation: false,
            child: SizedBox(
              height: 228,
              child: Row(
                children: [
                  for (var index = 0; index < parameters.bands.length; index++)
                    Expanded(child: _bandControl(context, parameters, index)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.t('Changes affect real Android playback and stay saved.'),
            textAlign: TextAlign.center,
            style: context.muted,
          ),
        ],
      ],
    ),
  );

  Widget _bandControl(
    BuildContext context,
    AndroidEqualizerParameters parameters,
    int index,
  ) {
    final band = parameters.bands[index];
    final gain = _gains[index];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Text(
            '${context.digits(gain.toStringAsFixed(0))} dB',
            textDirection: TextDirection.ltr,
            style: context.type.labelSmall,
          ),
          Expanded(
            child: RotatedBox(
              quarterTurns: 3,
              child: SizedBox(
                width: 172,
                child: AuralisGlassAppearance.isLiquid(context)
                    ? liquid.GlassSlider(
                        value: gain.clamp(
                          parameters.minDecibels,
                          parameters.maxDecibels,
                        ),
                        min: parameters.minDecibels,
                        max: parameters.maxDecibels,
                        activeColor: context.colors.primary,
                        onChanged: _isEnabled
                            ? (value) => _previewBand(index, value)
                            : null,
                        onChangeEnd: _isEnabled ? (_) => _commit() : null,
                      )
                    : Slider(
                        value: gain.clamp(
                          parameters.minDecibels,
                          parameters.maxDecibels,
                        ),
                        min: parameters.minDecibels,
                        max: parameters.maxDecibels,
                        onChanged: _isEnabled
                            ? (value) => _previewBand(index, value)
                            : null,
                        onChangeEnd: _isEnabled ? (_) => _commit() : null,
                      ),
              ),
            ),
          ),
          Text(
            _frequency(context, band.centerFrequency),
            textAlign: TextAlign.center,
            style: context.type.labelSmall,
          ),
        ],
      ),
    );
  }
}

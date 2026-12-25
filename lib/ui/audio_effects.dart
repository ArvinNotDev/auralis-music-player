import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/app_controller.dart';
import 'components.dart';

Future<void> openAudioEffects(BuildContext context, AppController app) =>
    sheet<void>(
      context,
      context.t('Audio effects'),
      (context, scrollController) => _AudioEffectsPage(
        app: app,
        scrollController: scrollController,
      ),
      fraction: .90,
    );

class _AudioEffectsPage extends StatefulWidget {
  const _AudioEffectsPage({
    required this.app,
    required this.scrollController,
  });
  final AppController app;
  final ScrollController scrollController;

  @override
  State<_AudioEffectsPage> createState() => _AudioEffectsPageState();
}

class _AudioEffectsPageState extends State<_AudioEffectsPage> {
  static const List<double> _bandFrequencies = [
    60.0,
    230.0,
    910.0,
    3600.0,
    14000.0,
  ];

  Object? _error;
  List<double> _gains = List<double>.filled(5, 0.0);
  double _minDecibels = -15.0;
  double _maxDecibels = 15.0;
  bool _loading = false;
  bool _isEnabled = false;
  String? _selectedPreset;
  bool _toggling = false;
  int? _session;
  int _loadRevision = 0;
  Timer? _preview;
  late final StreamSubscription<int?> _sessions;

  @override
  void initState() {
    super.initState();
    _isEnabled = widget.app.equalizerEnabled;
    _gains = _restoreGains(widget.app.equalizerGains);

    final player = widget.app.playback.player;
    _session = player.androidAudioSessionId;
    if (_session != null) unawaited(_load());

    _sessions = player.androidAudioSessionIdStream.distinct().listen((session) {
      if (!mounted || _session == session) return;
      _preview?.cancel();
      setState(() {
        _session = session;
        _loadRevision++;
        _minDecibels = -15.0;
        _maxDecibels = 15.0;
        _error = null;
        _loading = false;
      });
      if (session != null) unawaited(_load());
    });
  }

  List<double> _restoreGains(List<double> saved) {
    if (saved.isEmpty) return List<double>.filled(_bandFrequencies.length, 0.0);
    return List<double>.generate(_bandFrequencies.length, (index) {
      final position = saved.length <= 1
          ? 0.0
          : index * (saved.length - 1) / (_bandFrequencies.length - 1);
      final lower = position.floor();
      final upper = (lower + 1).clamp(0, saved.length - 1).toInt();
      final fraction = position - lower;
      final gain = saved[lower] + (saved[upper] - saved[lower]) * fraction;
      return gain.clamp(_minDecibels, _maxDecibels).toDouble();
    }, growable: false);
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
      setState(() {
        _minDecibels = parameters.minDecibels;
        _maxDecibels = parameters.maxDecibels;
        _gains = _gains
            .map((gain) => gain.clamp(_minDecibels, _maxDecibels).toDouble())
            .toList(growable: false);
      });
    } on Object catch (error) {
      if (mounted && revision == _loadRevision) setState(() => _error = error);
    } finally {
      if (mounted && revision == _loadRevision) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _preset(String preset) async {
    final shape = switch (preset) {
      'Bass' => const [4.0, 3.0, 0.0, -1.0, -2.0],
      'Vocals' => const [-2.0, 0.0, 3.0, 2.0, -1.0],
      'Treble' => const [-2.0, -1.0, 0.0, 2.0, 4.0],
      _ => const [0.0, 0.0, 0.0, 0.0, 0.0],
    };
    final gains = shape
        .map((gain) => gain.clamp(_minDecibels, _maxDecibels).toDouble())
        .toList(growable: false);
    setState(() {
      _gains = gains;
      _selectedPreset = preset;
    });
    await _commit();
  }

  Future<void> _commit() async {
    _preview?.cancel();
    try {
      await widget.app.setEqualizerGains(List<double>.unmodifiable(_gains));
    } on Object {
      if (mounted) {
        feedback(context, context.t('Audio effect could not be applied.'));
      }
    }
  }

  void _previewBand(int index, double value) {
    if (_gains[index] == value) return;
    setState(() {
      _selectedPreset = null;
      _gains[index] = value;
    });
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
  Widget build(BuildContext context) => ListView(
      controller: widget.scrollController,
      padding: pageInsets,
      children: [
        Glass(
          elevation: false,
          child: SwitchListTile.adaptive(
            secondary: Icon(
              Icons.graphic_eq_rounded,
              color: context.colors.primary,
            ),
            title: Text(context.t('Equalizer')),
            subtitle: Text(
              context.t('Customize the sound of every track in Auralis.'),
              style: context.muted,
            ),
            value: _isEnabled,
            onChanged: _toggling ? null : _enabled,
          ),
        ),
        const SizedBox(height: 12),
        if (_session == null)
          _statusMessage(
            context,
            Icons.tune_rounded,
            'Your sound profile is saved for all tracks and applies automatically when the equalizer is enabled.',
          )
        else if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          )
        else if (_error != null)
          _statusMessage(
            context,
            Icons.info_outline_rounded,
            'The device equalizer could not be queried. Your profile stays saved and applies when equalizer support is available and enabled.',
            action: LiquidAction.icon(
              onPressed: _load,
              label: Text(context.t('Retry')),
              icon: const Icon(Icons.refresh_rounded),
              secondary: true,
            ),
          )
        else
          _statusMessage(
            context,
            Icons.check_circle_outline_rounded,
            'Changes affect every track played in Auralis.',
          ),
        const SizedBox(height: 18),
        SectionTitle(context.t('Presets')),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in const ['Flat', 'Bass', 'Vocals', 'Treble'])
              LiquidAction.icon(
                onPressed: _toggling ? null : () => _preset(preset),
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
                secondary: _selectedPreset != preset,
              ),
          ],
        ),
        const SizedBox(height: 16),
        SectionTitle(context.t('Equalizer bands')),
        Glass(
          elevation: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
              final width =
                  (_bandFrequencies.length * 62.0 * scale.clamp(1.0, 3.0))
                      .clamp(constraints.maxWidth, double.infinity)
                      .toDouble();
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  height: 188 + 48 * scale,
                  child: Row(
                    children: [
                      for (var index = 0;
                          index < _bandFrequencies.length;
                          index++)
                        Expanded(child: _bandControl(context, index)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Text(
          context.t(
            'You can adjust your sound profile even while the equalizer is off.',
          ),
          textAlign: TextAlign.center,
          style: context.muted,
        ),
      ],
  );

  Widget _statusMessage(
    BuildContext context,
    IconData icon,
    String message, {
    Widget? action,
  }) => Glass(
    elevation: false,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: context.colors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(context.t(message), style: context.muted)),
          if (action != null) ...[
            const SizedBox(width: 8),
            action,
          ],
        ],
      ),
    ),
  );

  Widget _bandControl(BuildContext context, int index) {
    final frequency = _bandFrequencies[index];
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
                child: Slider(
                  value: gain.clamp(_minDecibels, _maxDecibels).toDouble(),
                  min: _minDecibels,
                  max: _maxDecibels,
                  semanticFormatterCallback: (value) =>
                      '${_frequency(context, frequency)}, ${context.digits(value.toStringAsFixed(1))} dB',
                  onChanged: _toggling
                      ? null
                      : (value) => _previewBand(index, value),
                  onChangeEnd: _toggling ? null : (_) => _commit(),
                ),
              ),
            ),
          ),
          Text(
            _frequency(context, frequency),
            textAlign: TextAlign.center,
            style: context.type.labelSmall,
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:audio_service/audio_service.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart' show PlayerState, ProcessingState;

import '../app/strings.dart';
import '../music/app_controller.dart';
import 'components.dart';
import 'queue.dart';
import 'lyrics.dart';
import 'audio_effects.dart';
import 'tracks.dart';

const _artHero = 'auralis-current-artwork';

Future<void> openPlayer(BuildContext context, AppController app) =>
    present<void>(context, _Player(app: app), player: true);

class MiniPlayer extends StatefulWidget {
  const MiniPlayer({required this.app, super.key});
  final AppController app;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  double _dragDistance = 0;
  double _horizontalOffset = 0;
  double _verticalOffset = 0;
  double? _scrubPosition;
  bool _fingerDown = false;
  int _pendingTrackChange = 0;
  bool _pendingExpand = false;

  void _startVerticalDrag(DragStartDetails details) {
    _fingerDown = true;
    _dragDistance = 0;
  }

  void _updateVerticalDrag(DragUpdateDetails details) {
    _dragDistance += details.delta.dy;
    setState(() {
      _verticalOffset = _dragDistance.clamp(-120.0, 70.0);
    });
  }

  void _finishVerticalDrag(DragEndDetails details) {
    final shouldExpand =
        _dragDistance < -48 || (details.primaryVelocity ?? 0) < -500;
    _fingerDown = false;
    _pendingExpand = shouldExpand;
    setState(() => _verticalOffset = shouldExpand ? -85 : 0);
    _dragDistance = 0;
  }

  void _startHorizontalDrag(DragStartDetails details) {
    _fingerDown = true;
    _pendingTrackChange = 0;
  }

  void _updateHorizontalDrag(DragUpdateDetails details) {
    setState(() {
      _horizontalOffset = (_horizontalOffset + details.delta.dx).clamp(
        -150.0,
        150.0,
      );
    });
  }

  void _finishHorizontalDrag(DragEndDetails details) {
    final offset = _horizontalOffset;
    final velocity = details.primaryVelocity ?? 0;
    _pendingTrackChange = offset < -55 || velocity < -450
        ? 1
        : offset > 55 || velocity > 450
        ? -1
        : 0;
    final width = MediaQuery.sizeOf(context).width;
    _fingerDown = false;
    _pendingExpand = false;
    setState(() {
      _horizontalOffset = _pendingTrackChange == 0
          ? 0
          : (_pendingTrackChange > 0 ? -1 : 1) * width * .32;
    });
  }

  void _finishMotion() {
    if (_pendingExpand) {
      _pendingExpand = false;
      if (mounted) {
        setState(() => _verticalOffset = 0);
        openPlayer(context, widget.app);
      }
      return;
    }
    final direction = _pendingTrackChange;
    if (direction != 0) {
      _pendingTrackChange = 0;
      setState(() => _horizontalOffset = 0);
      final action = direction > 0
          ? widget.app.playback.skipToNext
          : widget.app.playback.skipToPrevious;
      attempt(context, action, error: playbackError);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<MediaItem?>(
    stream: widget.app.playback.mediaItem,
    initialData: widget.app.playback.mediaItem.value,
    builder: (context, snapshot) {
      final item = snapshot.data;
      return AnimatedSize(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 190),
        curve: Curves.easeOutCubic,
        alignment: Alignment.bottomCenter,
        child: item == null
            ? const SizedBox(width: double.infinity)
            : GestureDetector(
                behavior: HitTestBehavior.translucent,
                onVerticalDragStart: _startVerticalDrag,
                onVerticalDragUpdate: _updateVerticalDrag,
                onVerticalDragEnd: _finishVerticalDrag,
                onVerticalDragCancel: () => setState(() {
                  _fingerDown = false;
                  _verticalOffset = 0;
                  _pendingExpand = false;
                }),
                onHorizontalDragStart: _startHorizontalDrag,
                onHorizontalDragUpdate: _updateHorizontalDrag,
                onHorizontalDragEnd: _finishHorizontalDrag,
                onHorizontalDragCancel: () => setState(() {
                  _fingerDown = false;
                  _horizontalOffset = 0;
                  _pendingTrackChange = 0;
                }),
                child: AnimatedContainer(
                  duration: _fingerDown
                      ? Duration.zero
                      : const Duration(milliseconds: 165),
                  curve: Curves.easeOutCubic,
                  transform: Matrix4.translationValues(
                    _horizontalOffset,
                    _verticalOffset,
                    0,
                  ),
                  onEnd: _finishMotion,
                  child: Glass(
                    radius: 23,
                    blur: true,
                    elevation: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 5, 6, 3),
                          child: Row(
                            children: [
                              Expanded(
                                child: Semantics(
                                  button: true,
                                  hint: context.t('Open player'),
                                  child: LiquidPress(
                                    radius: 14,
                                    onTap: () =>
                                        openPlayer(context, widget.app),
                                    child: Padding(
                                      padding: const EdgeInsets.all(4),
                                      child: Row(
                                        children: [
                                          SizedBox.square(
                                            dimension: 44,
                                            child: Hero(
                                              tag: _artHero,
                                              child: Artwork(
                                                path: artworkPath(item.artUri),
                                                decodeSize: 176,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 11),
                                          Expanded(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item.title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style:
                                                      context.type.titleMedium,
                                                ),
                                                Text(
                                                  context.artist(item.artist),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: context.type.bodySmall
                                                      ?.copyWith(
                                                        color: context
                                                            .colors
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              _PlayButton(app: widget.app),
                              LiquidIcon(
                                tooltip: context.t('Next'),
                                onPressed: () => attempt(
                                  context,
                                  widget.app.playback.skipToNext,
                                  error: playbackError,
                                ),
                                icon: const Icon(Icons.skip_next_rounded),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(15, 2, 15, 9),
                          child: StreamBuilder<Duration>(
                            stream: widget.app.playback.player.positionStream,
                            initialData: widget.app.playback.player.position,
                            builder: (context, position) {
                              final duration =
                                  (widget.app.playback.player.duration ??
                                          item.duration ??
                                          Duration.zero)
                                      .inMilliseconds;
                              final value = duration <= 0
                                  ? 0.0
                                  : ((position.data?.inMilliseconds ?? 0) /
                                            duration)
                                        .clamp(0.0, 1.0)
                                        .toDouble();
                              final max = duration <= 0
                                  ? 1.0
                                  : duration.toDouble();
                              final scrub = _scrubPosition ?? value * max;
                              return Directionality(
                                textDirection: TextDirection.ltr,
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 2.5,
                                    thumbShape: const RoundSliderThumbShape(
                                      enabledThumbRadius: 4,
                                    ),
                                    overlayShape: const RoundSliderOverlayShape(
                                      overlayRadius: 12,
                                    ),
                                  ),
                                  child: Slider(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    value: scrub.clamp(0.0, max),
                                    max: max,
                                    semanticFormatterCallback: (milliseconds) =>
                                        context.time(
                                          Duration(
                                            milliseconds: milliseconds.round(),
                                          ),
                                        ),
                                    onChanged: duration <= 0
                                        ? null
                                        : (position) => setState(
                                            () => _scrubPosition = position,
                                          ),
                                    onChangeEnd: duration <= 0
                                        ? null
                                        : (position) {
                                            setState(
                                              () => _scrubPosition = null,
                                            );
                                            attempt(
                                              context,
                                              () => widget.app.playback.seek(
                                                Duration(
                                                  milliseconds: position
                                                      .round(),
                                                ),
                                              ),
                                              error: playbackError,
                                            );
                                          },
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      );
    },
  );
}

class _Player extends StatefulWidget {
  const _Player({required this.app});
  final AppController app;

  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  double _dismissDrag = 0;
  AppController get app => widget.app;

  void _dragUpdate(DragUpdateDetails details) {
    setState(() {
      _dismissDrag = (_dismissDrag + details.delta.dy).clamp(0.0, 420.0);
    });
  }

  void _dragEnd(DragEndDetails details) {
    final close =
        _dismissDrag > 100 ||
        ((details.primaryVelocity ?? 0) > 650 && _dismissDrag > 24);
    if (close) {
      Navigator.maybePop(context);
    } else {
      setState(() => _dismissDrag = 0);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: StreamBuilder<MediaItem?>(
      stream: app.playback.mediaItem,
      initialData: app.playback.mediaItem.value,
      builder: (context, snapshot) {
        final item = snapshot.data;
        final path = artworkPath(item?.artUri);
        return AnimatedContainer(
          duration: _dismissDrag == 0
              ? const Duration(milliseconds: 190)
              : Duration.zero,
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _dismissDrag, 0),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _Atmosphere(path: path),
              SafeArea(
                child: Column(
                  children: [
                    _header(context, item),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, bounds) {
                          if (item == null) {
                            return ListView(
                              padding: pageInsets,
                              children: [
                                BlankState(
                                  icon: Icons.headphones_rounded,
                                  title: context.t('Nothing playing'),
                                  detail: context.t(
                                    'Pick a song from your library to start listening.',
                                  ),
                                  action: FilledButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: Text(context.t('Back')),
                                  ),
                                ),
                              ],
                            );
                          }
                          final artSize = (bounds.maxHeight - 262)
                              .clamp(130.0, 420.0)
                              .toDouble();
                          final side = (bounds.maxWidth - 44)
                              .clamp(100.0, artSize)
                              .toDouble();
                          return SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(22, 10, 22, 16),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 440,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Center(
                                      child: SizedBox.square(
                                        dimension: side,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              24,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: context.colors.shadow
                                                    .withValues(alpha: .26),
                                                blurRadius: 26,
                                                offset: const Offset(0, 12),
                                              ),
                                            ],
                                          ),
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () =>
                                                openLyrics(context, app, item),
                                            child: Semantics(
                                              button: true,
                                              label: context.t('Open lyrics'),
                                              child: Hero(
                                                tag: _artHero,
                                                child: AnimatedSwitcher(
                                                  duration:
                                                      MediaQuery.disableAnimationsOf(
                                                        context,
                                                      )
                                                      ? Duration.zero
                                                      : const Duration(
                                                          milliseconds: 330,
                                                        ),
                                                  switchInCurve:
                                                      Curves.easeOutCubic,
                                                  child: Artwork(
                                                    key: ValueKey(item.id),
                                                    path: path,
                                                    decodeSize: 820,
                                                    radius: 24,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 17),
                                    _TrackInfo(app: app, item: item),
                                    _PlaybackWarning(app: app),
                                    _Timeline(
                                      key: ValueKey(item.id),
                                      app: app,
                                      fallback: item.duration ?? Duration.zero,
                                    ),
                                    const SizedBox(height: 7),
                                    Glass(
                                      radius: 32,
                                      elevation: false,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 7,
                                        ),
                                        child: Wrap(
                                          alignment: WrapAlignment.spaceEvenly,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            ModeButton(app: app, shuffle: true),
                                            LiquidIcon(
                                              tooltip: context.t('Previous'),
                                              onPressed: () => attempt(
                                                context,
                                                app.playback.skipToPrevious,
                                                error: playbackError,
                                              ),
                                              iconSize: 32,
                                              icon: const Icon(
                                                Icons.skip_previous_rounded,
                                              ),
                                            ),
                                            _PlayButton(app: app, large: true),
                                            LiquidIcon(
                                              tooltip: context.t('Next'),
                                              onPressed: () => attempt(
                                                context,
                                                app.playback.skipToNext,
                                                error: playbackError,
                                              ),
                                              iconSize: 32,
                                              icon: const Icon(
                                                Icons.skip_next_rounded,
                                              ),
                                            ),
                                            ModeButton(
                                              app: app,
                                              shuffle: false,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 7),
                                    Wrap(
                                      alignment: WrapAlignment.center,
                                      spacing: 12,
                                      children: [
                                        LiquidAction.icon(
                                          onPressed: () =>
                                              openQueue(context, app),
                                          icon: const Icon(
                                            Icons.queue_music_rounded,
                                          ),
                                          label: Text(context.t('Queue')),
                                          secondary: true,
                                        ),
                                        StreamBuilder<double>(
                                          stream:
                                              app.playback.player.speedStream,
                                          initialData:
                                              app.playback.player.speed,
                                          builder: (context, speed) =>
                                              LiquidAction.icon(
                                                onPressed: () =>
                                                    openSpeed(context, app),
                                                icon: const Icon(
                                                  Icons.speed_rounded,
                                                ),
                                                label: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      context.t(
                                                        'Playback speed',
                                                      ),
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Directionality(
                                                      textDirection:
                                                          TextDirection.ltr,
                                                      child: Text(
                                                        speedLabel(
                                                          context,
                                                          speed.data ?? 1,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                secondary: true,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );

  Widget _header(BuildContext context, MediaItem? item) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(16, 7, 12, 3),
    child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragUpdate: _dragUpdate,
      onVerticalDragEnd: _dragEnd,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 4,
            decoration: BoxDecoration(
              color: context.colors.onSurfaceVariant.withValues(alpha: .38),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              LiquidIcon.filledTonal(
                tooltip: context.t('Collapse player'),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.keyboard_arrow_down_rounded),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      context.t('Now playing'),
                      style: context.type.labelLarge?.copyWith(
                        color: context.colors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.t('Local library'),
                      style: context.muted,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.t('Queue'),
                onPressed: () => openQueue(context, app),
                icon: const Icon(Icons.queue_music_rounded),
              ),
              if (item != null)
                IconButton(
                  tooltip: context.t('More options'),
                  onPressed: () {
                    final track =
                        app.tracks
                            .where((track) => track.id == item.id)
                            .firstOrNull ??
                        app.playback.currentQueue
                            .where((track) => track.id == item.id)
                            .firstOrNull;
                    if (track != null) trackMenu(context, app, track);
                  },
                  icon: const Icon(Icons.more_horiz_rounded),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _Atmosphere extends StatelessWidget {
  const _Atmosphere({this.path});
  final String? path;
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final base = colors.surfaceContainerLowest;
    final artTint = Color.alphaBlend(
      colors.secondary.withValues(alpha: .19),
      base,
    );
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: artTint),
          if (path != null && GlassQuality.of(context))
            ClipRect(
              child: Opacity(
                opacity: .20,
                child: Artwork(path: path, decodeSize: 360, radius: 0),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  artTint.withValues(alpha: .90),
                  base.withValues(alpha: .93),
                  base,
                ],
                stops: const [0, .57, 1],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackInfo extends StatelessWidget {
  const _TrackInfo({required this.app, required this.item});
  final AppController app;
  final MediaItem item;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _MarqueeTitle(key: ValueKey(item.id), title: item.title),
            const SizedBox(height: 3),
            Text(
              context.artist(item.artist),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.type.titleMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            if (item.album != null &&
                item.album!.isNotEmpty &&
                item.album != 'Unknown album')
              Text(
                item.album!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
      ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final track = app.tracks
              .where((track) => track.id == item.id)
              .firstOrNull;
          if (track == null) return const SizedBox.shrink();
          return LiquidIcon.filledTonal(
            tooltip: context.t(
              track.favorite ? 'Remove favorite' : 'Add to favorites',
            ),
            isSelected: track.favorite,
            onPressed: () => attempt(context, () => app.toggleFavorite(track)),
            selectedIcon: Icon(
              Icons.favorite_rounded,
              color: context.colors.primary,
            ),
            icon: const Icon(Icons.favorite_border_rounded),
          );
        },
      ),
      LiquidIcon.filledTonal(
        tooltip: context.t('Audio effects'),
        size: 42,
        iconSize: 20,
        onPressed: () => openAudioEffects(context, app),
        icon: const Icon(Icons.equalizer_rounded),
      ),
    ],
  );
}

class _MarqueeTitle extends StatefulWidget {
  const _MarqueeTitle({required this.title, super.key});
  final String title;

  @override
  State<_MarqueeTitle> createState() => _MarqueeTitleState();
}

class _MarqueeTitleState extends State<_MarqueeTitle> {
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !MediaQuery.disableAnimationsOf(context)) {
        unawaited(_cycle());
      }
    });
  }

  Future<void> _cycle() async {
    while (mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 2100));
      if (!mounted || !_scroll.hasClients) continue;
      final end = _scroll.position.maxScrollExtent;
      if (end < 2) continue;
      final millis = (end / 28 * 1000).round().clamp(1800, 9000);
      try {
        await _scroll.animateTo(
          end,
          duration: Duration(milliseconds: millis),
          curve: Curves.linear,
        );
        if (!mounted) return;
        await Future<void>.delayed(const Duration(milliseconds: 1850));
        if (!mounted) return;
        await _scroll.animateTo(
          0,
          duration: Duration(milliseconds: (millis * .72).round()),
          curve: Curves.easeInOutCubic,
        );
      } on Object {
        if (!mounted) return;
      }
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = context.type.headlineSmall;
    if (MediaQuery.disableAnimationsOf(context)) {
      return SizedBox(
        height: (style?.fontSize ?? 24) * (style?.height ?? 1.2),
        child: Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      );
    }
    return Semantics(
      label: widget.title,
      child: SizedBox(
        height: (style?.fontSize ?? 24) * (style?.height ?? 1.2),
        child: ClipRect(
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: ExcludeSemantics(
              child: Text(widget.title, softWrap: false, style: style),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.app, this.large = false});
  final AppController app;
  final bool large;

  @override
  Widget build(BuildContext context) => StreamBuilder<PlayerState>(
    stream: app.playback.player.playerStateStream,
    initialData: app.playback.player.playerState,
    builder: (context, snapshot) {
      final state = snapshot.data;
      final completed = state?.processingState == ProcessingState.completed;
      final playing = state?.playing == true && !completed;
      final busy =
          state?.processingState == ProcessingState.buffering ||
          state?.processingState == ProcessingState.loading;
      final icon = busy && playing
          ? SizedBox.square(
              dimension: large ? 26 : 19,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: large
                    ? context.colors.onPrimary
                    : context.colors.primary,
              ),
            )
          : Icon(
              playing
                  ? Icons.pause_rounded
                  : completed
                  ? Icons.replay_rounded
                  : Icons.play_arrow_rounded,
              key: ValueKey((playing, completed)),
            );
      final tooltip = context.t(
        playing
            ? 'Pause'
            : completed
            ? 'Replay'
            : 'Play',
      );
      Future<void> control() => attempt(context, () async {
        if (playing) {
          await app.playback.pause();
        } else {
          if (completed) await app.playback.seek(Duration.zero);
          await app.playback.play();
        }
      }, error: playbackError);
      final visual = AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 175),
        child: icon,
      );
      return LiquidIcon(
        tooltip: tooltip,
        onPressed: control,
        icon: visual,
        iconSize: large ? 35 : 28,
        size: large ? 60 : 48,
        prominent: large,
      );
    },
  );
}

class _Timeline extends StatefulWidget {
  const _Timeline({required this.app, required this.fallback, super.key});
  final AppController app;
  final Duration fallback;
  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  double? _scrub;
  @override
  Widget build(BuildContext context) {
    final player = widget.app.playback.player;
    return StreamBuilder<Duration?>(
      stream: player.durationStream,
      initialData: player.duration,
      builder: (context, durationSnapshot) => StreamBuilder<Duration>(
        stream: player.positionStream,
        initialData: player.position,
        builder: (context, positionSnapshot) {
          final duration = durationSnapshot.data ?? widget.fallback;
          final max = duration.inMilliseconds.clamp(1, 1 << 53).toDouble();
          final value =
              (_scrub ??
                      (positionSnapshot.data ?? Duration.zero).inMilliseconds
                          .toDouble())
                  .clamp(0.0, max)
                  .toDouble();
          return Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                  ),
                  child: Slider(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    value: value,
                    max: max,
                    semanticFormatterCallback: (value) =>
                        context.time(Duration(milliseconds: value.round())),
                    onChanged: duration <= Duration.zero
                        ? null
                        : (value) => setState(() => _scrub = value),
                    onChangeEnd: (value) {
                      setState(() => _scrub = null);
                      attempt(
                        context,
                        () => widget.app.playback.seek(
                          Duration(milliseconds: value.round()),
                        ),
                        error: playbackError,
                      );
                    },
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      context.time(Duration(milliseconds: value.round())),
                      style: context.muted,
                    ),
                    Text(context.time(duration), style: context.muted),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PlaybackWarning extends StatelessWidget {
  const _PlaybackWarning({required this.app});
  final AppController app;
  @override
  Widget build(BuildContext context) => StreamBuilder<bool>(
    stream: app.playback.playbackState
        .map((state) => state.processingState == AudioProcessingState.error)
        .distinct(),
    initialData:
        app.playback.playbackState.value.processingState ==
        AudioProcessingState.error,
    builder: (context, snapshot) => snapshot.data != true
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Text(
              context.t(playbackError),
              style: context.type.bodyMedium?.copyWith(
                color: context.colors.error,
              ),
            ),
          ),
  );
}

class ModeButton extends StatelessWidget {
  const ModeButton({required this.app, required this.shuffle, super.key});
  final AppController app;
  final bool shuffle;

  @override
  Widget build(BuildContext context) {
    (AudioServiceShuffleMode, AudioServiceRepeatMode) modes(
      PlaybackState state,
    ) => (state.shuffleMode, state.repeatMode);
    return StreamBuilder<(AudioServiceShuffleMode, AudioServiceRepeatMode)>(
      stream: app.playback.playbackState.map(modes).distinct(),
      initialData: modes(app.playback.playbackState.value),
      builder: (context, snapshot) {
        final current = snapshot.data!;
        final enabled = shuffle
            ? current.$1 != AudioServiceShuffleMode.none
            : current.$2 != AudioServiceRepeatMode.none;
        final repeat = current.$2;
        final label = shuffle
            ? (enabled ? 'Shuffle on' : 'Shuffle')
            : switch (repeat) {
                AudioServiceRepeatMode.none => 'Repeat off',
                AudioServiceRepeatMode.one => 'Repeat one',
                _ => 'Repeat all',
              };
        final icon = shuffle
            ? Icons.shuffle_rounded
            : repeat == AudioServiceRepeatMode.one
            ? Icons.repeat_one_rounded
            : Icons.repeat_rounded;
        return AnimatedContainer(
          duration: gentle,
          decoration: BoxDecoration(
            color: context.colors.primary.withValues(alpha: enabled ? .15 : 0),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            tooltip: context.t(label),
            color: enabled
                ? context.colors.primary
                : context.colors.onSurfaceVariant,
            icon: Icon(icon, size: 21),
            onPressed: () => attempt(
              context,
              () => shuffle
                  ? app.playback.setShuffleMode(
                      enabled
                          ? AudioServiceShuffleMode.none
                          : AudioServiceShuffleMode.all,
                    )
                  : app.playback.setRepeatMode(switch (repeat) {
                      AudioServiceRepeatMode.none => AudioServiceRepeatMode.all,
                      AudioServiceRepeatMode.all => AudioServiceRepeatMode.one,
                      _ => AudioServiceRepeatMode.none,
                    }),
            ),
          ),
        );
      },
    );
  }
}

String speedLabel(BuildContext context, double speed) =>
    '${context.digits(speed.toString().replaceFirst(RegExp(r'\.0$'), ''))}×';

Future<void> openSpeed(BuildContext context, AppController app) async {
  final speed = await options(context, context.t('Playback speed'), [
    for (final value in [.5, .75, 1.0, 1.25, 1.5, 1.75, 2.0])
      (
        value: value,
        label: speedLabel(context, value),
        icon: Icons.speed_rounded,
        selected: value == app.playback.player.speed,
      ),
  ]);
  if (context.mounted && speed != null) {
    await attempt(context, () => app.playback.setSpeed(speed));
  }
}

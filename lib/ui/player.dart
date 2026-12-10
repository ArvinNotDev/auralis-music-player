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

Future<void> openPlayer(BuildContext context, AppController app) async {
  final route = _PlayerRoute(app, MediaQuery.disableAnimationsOf(context));
  await Navigator.of(context).push<void>(route);
}

class _PlayerRoute extends PageRouteBuilder<void> {
  _PlayerRoute(AppController app, bool reduced)
    : super(
        opaque: false,
        transitionDuration: reduced
            ? Duration.zero
            : const Duration(milliseconds: 300),
        reverseTransitionDuration: reduced
            ? Duration.zero
            : const Duration(milliseconds: 240),
        pageBuilder: (context, _, _) => _Player(app: app),
        transitionsBuilder: (context, animation, _, child) => SlideTransition(
          position: animation.drive(
            Tween(begin: const Offset(0, 1), end: Offset.zero),
          ),
          child: child,
        ),
      );

  bool get canDrag => isCurrent && controller?.isCompleted == true;

  void dragBy(double fraction) {
    final motion = controller!;
    motion.value = (motion.value - fraction).clamp(.01, 1.0);
  }

  void settle(double velocity, {bool cancel = false}) {
    final motion = controller!;
    if (!cancel &&
        isCurrent &&
        (motion.value < .76 || (motion.value < .98 && velocity > 600)) &&
        velocity > -500) {
      navigator!.pop();
    } else if (isCurrent) {
      motion.animateTo(
        1,
        duration: const Duration(milliseconds: 210),
        curve: Curves.easeOutCubic,
      );
    }
  }
}

class MiniPlayer extends StatefulWidget {
  const MiniPlayer({required this.app, super.key});
  final AppController app;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  double _horizontalOffset = 0;
  double _verticalOffset = 0;
  bool _fingerDown = false;
  bool _opening = false;
  bool _skipping = false;

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    try {
      await openPlayer(context, widget.app);
    } finally {
      _opening = false;
    }
  }

  void _startDrag(DragStartDetails _) {
    setState(() {
      _fingerDown = true;
      _horizontalOffset = 0;
      _verticalOffset = 0;
    });
  }

  void _resetDrag() => setState(() {
    _fingerDown = false;
    _horizontalOffset = 0;
    _verticalOffset = 0;
  });

  void _updateVerticalDrag(DragUpdateDetails details) => setState(() {
    _verticalOffset = (_verticalOffset + details.delta.dy).clamp(-140.0, 28.0);
  });

  void _finishVerticalDrag(DragEndDetails details) {
    final expand =
        _verticalOffset < -44 ||
        ((details.primaryVelocity ?? 0) < -500 && _verticalOffset < 0);
    _resetDrag();
    if (expand) _open();
  }

  void _updateHorizontalDrag(DragUpdateDetails details) => setState(() {
    _horizontalOffset = (_horizontalOffset + details.delta.dx).clamp(
      -130.0,
      130.0,
    );
  });

  Future<void> _finishHorizontalDrag(DragEndDetails details) async {
    final offset = _horizontalOffset;
    final velocity = details.primaryVelocity ?? 0;
    final commit =
        offset.abs() > 52 || (offset.abs() > 8 && velocity.abs() > 475);
    _resetDrag();
    if (!commit || _skipping) return;
    final forward = Directionality.of(context) == TextDirection.ltr
        ? offset < 0
        : offset > 0;
    _skipping = true;
    try {
      await attempt(
        context,
        forward
            ? widget.app.playback.skipToNext
            : widget.app.playback.skipToPrevious,
        error: playbackError,
      );
    } finally {
      _skipping = false;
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
                onVerticalDragStart: _startDrag,
                onVerticalDragUpdate: _updateVerticalDrag,
                onVerticalDragEnd: _finishVerticalDrag,
                onVerticalDragCancel: _resetDrag,
                onHorizontalDragStart: _startDrag,
                onHorizontalDragUpdate: _updateHorizontalDrag,
                onHorizontalDragEnd: _finishHorizontalDrag,
                onHorizontalDragCancel: _resetDrag,
                child: AnimatedContainer(
                  duration:
                      _fingerDown || MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 165),
                  curve: Curves.easeOutCubic,
                  transform: Matrix4.translationValues(
                    _horizontalOffset,
                    _verticalOffset,
                    0,
                  ),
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
                                    onTap: _open,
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
                          padding: const EdgeInsets.symmetric(horizontal: 13),
                          child: _Timeline(
                            key: ValueKey(item.id),
                            app: widget.app,
                            item: item,
                            compact: true,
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
  _PlayerRoute? _dragRoute;
  AppController get app => widget.app;

  void _dragStart(DragStartDetails _) {
    final route = ModalRoute.of(context);
    if (route is _PlayerRoute && route.canDrag) _dragRoute = route;
  }

  void _dragUpdate(DragUpdateDetails details) =>
      _dragRoute?.dragBy(details.delta.dy / MediaQuery.sizeOf(context).height);

  void _dragEnd(DragEndDetails details) =>
      _settle(details.primaryVelocity ?? 0);

  void _settle(double velocity, {bool cancel = false}) {
    final route = _dragRoute;
    _dragRoute = null;
    route?.settle(velocity, cancel: cancel);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: StreamBuilder<MediaItem?>(
      stream: app.playback.mediaItem,
      initialData: app.playback.mediaItem.value,
      builder: (context, snapshot) {
        final item = snapshot.data;
        final path = artworkPath(item?.artUri);
        return RepaintBoundary(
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
                                            onVerticalDragStart: _dragStart,
                                            onVerticalDragUpdate: _dragUpdate,
                                            onVerticalDragEnd: _dragEnd,
                                            onVerticalDragCancel: () =>
                                                _settle(0, cancel: true),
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
                                      item: item,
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
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceEvenly,
                                          children: [
                                            Expanded(
                                              child: ModeButton(
                                                app: app,
                                                shuffle: true,
                                              ),
                                            ),
                                            Expanded(
                                              child: LiquidIcon(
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
                                            ),
                                            _PlayButton(app: app, large: true),
                                            Expanded(
                                              child: LiquidIcon(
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
                                            ),
                                            Expanded(
                                              child: ModeButton(
                                                app: app,
                                                shuffle: false,
                                              ),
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
                                        LiquidAction.icon(
                                          onPressed: () =>
                                              openLyrics(context, app, item),
                                          icon: const Icon(
                                            Icons.lyrics_rounded,
                                          ),
                                          label: Text(context.t('Lyrics')),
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
      onVerticalDragStart: _dragStart,
      onVerticalDragUpdate: _dragUpdate,
      onVerticalDragEnd: _dragEnd,
      onVerticalDragCancel: () => _settle(0, cancel: true),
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

class _MarqueeTitle extends StatelessWidget {
  const _MarqueeTitle({required this.title, super.key});
  final String title;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style
        .merge(context.type.headlineSmall);
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        Widget text({bool ellipsis = false}) => Text(
          title,
          style: style,
          textDirection: direction,
          maxLines: 1,
          softWrap: false,
          overflow: ellipsis ? TextOverflow.ellipsis : TextOverflow.visible,
        );
        if (MediaQuery.disableAnimationsOf(context) ||
            !bounds.hasBoundedWidth) {
          return text(ellipsis: true);
        }
        final painter = TextPainter(
          text: TextSpan(text: title, style: style),
          textDirection: direction,
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final overflow = painter.width - bounds.maxWidth;
        final height = painter.height;
        painter.dispose();
        if (overflow <= 1) return text(ellipsis: true);
        return _MarqueeMotion(
          key: ValueKey((title, overflow, direction)),
          distance: overflow.ceilToDouble() + 1,
          label: title,
          child: SizedBox(height: height, child: text()),
        );
      },
    );
  }
}

class _MarqueeMotion extends StatefulWidget {
  const _MarqueeMotion({
    required this.distance,
    required this.label,
    required this.child,
    super.key,
  });
  final double distance;
  final String label;
  final Widget child;

  @override
  State<_MarqueeMotion> createState() => _MarqueeMotionState();
}

class _MarqueeMotionState extends State<_MarqueeMotion>
    with SingleTickerProviderStateMixin {
  late final int _travel = (widget.distance * 1000 / 30).round().clamp(
    900,
    10000,
  );
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 3000 + _travel * 2),
  )..repeat();
  late final Animation<double> _progress = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(0.0), weight: 1800),
    TweenSequenceItem(
      tween: Tween(begin: 0.0, end: 1.0),
      weight: _travel.toDouble(),
    ),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 1200),
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 0.0),
      weight: _travel.toDouble(),
    ),
  ]).animate(_motion);

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sign = Directionality.of(context) == TextDirection.rtl ? 1 : -1;
    return Semantics(
      label: widget.label,
      child: ClipRect(
        child: OverflowBox(
          alignment: AlignmentDirectional.centerStart,
          maxWidth: double.infinity,
          child: AnimatedBuilder(
            animation: _progress,
            child: ExcludeSemantics(child: widget.child),
            builder: (_, child) => Transform.translate(
              offset: Offset(sign * widget.distance * _progress.value, 0),
              child: child,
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
  const _Timeline({
    required this.app,
    required this.item,
    this.compact = false,
    super.key,
  });
  final AppController app;
  final MediaItem item;
  final bool compact;
  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  double? _scrub;
  int _revision = 0;

  Future<void> _commit(double value) async {
    final revision = ++_revision;
    setState(() => _scrub = value);
    await attempt(
      context,
      () => widget.app.playback.seekForTrack(
        widget.item.id,
        Duration(milliseconds: value.round()),
      ),
      error: playbackError,
    );
    if (mounted && revision == _revision) setState(() => _scrub = null);
  }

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
          final duration =
              durationSnapshot.data ?? widget.item.duration ?? Duration.zero;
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
                    trackHeight: widget.compact ? 2.5 : 3,
                    thumbShape: RoundSliderThumbShape(
                      enabledThumbRadius: widget.compact ? 4 : 6,
                    ),
                    overlayShape: RoundSliderOverlayShape(
                      overlayRadius: widget.compact ? 12 : 20,
                    ),
                  ),
                  child: Slider(
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.compact ? 12 : 0,
                      vertical: widget.compact ? 13 : 16,
                    ),
                    value: value,
                    max: max,
                    semanticFormatterCallback: (value) =>
                        context.time(Duration(milliseconds: value.round())),
                    onChanged: duration <= Duration.zero
                        ? null
                        : (value) => setState(() {
                            _revision++;
                            _scrub = value;
                          }),
                    onChangeEnd: duration <= Duration.zero ? null : _commit,
                  ),
                ),
                if (!widget.compact)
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

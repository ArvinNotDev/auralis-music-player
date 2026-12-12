import 'dart:async';

import 'package:audio_service/audio_service.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' show PlayerState, ProcessingState;

import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/track.dart';
import 'components.dart';
import 'queue.dart';
import 'lyrics.dart';
import 'audio_effects.dart';
import 'tracks.dart';
import 'edit_metadata.dart';

const _artHero = 'auralis-current-artwork';
const _trackActions = MethodChannel('dev.auralis.auralis/track_actions');

Future<void> _openPlayer(BuildContext context, AppController app) =>
    Navigator.of(context).push<void>(
      _PlayerRoute(app, MediaQuery.disableAnimationsOf(context)),
    );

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
  bool _dismissed = false;
  late final StreamSubscription<PlayerState> _playerStateSubscription;

  @override
  void initState() {
    super.initState();
    _playerStateSubscription = widget.app.playback.player.playerStateStream
        .listen((state) {
          if (state.playing && _dismissed && mounted) {
            setState(() => _dismissed = false);
          }
        });
  }

  @override
  void dispose() {
    unawaited(_playerStateSubscription.cancel());
    super.dispose();
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    try {
      await _openPlayer(context, widget.app);
    } finally {
      _opening = false;
    }
  }

  void _startVerticalDrag(DragStartDetails _) {
    setState(() {
      _fingerDown = true;
      _horizontalOffset = 0;
      _verticalOffset = 0;
    });
  }

  void _resetVerticalDrag() {
    if (!mounted) return;
    setState(() {
      _fingerDown = false;
      _horizontalOffset = 0;
      _verticalOffset = 0;
    });
  }

  void _updateVerticalDrag(DragUpdateDetails details) => setState(() {
    _verticalOffset = (_verticalOffset + details.delta.dy).clamp(
      -220.0,
      220.0,
    );
  });

  void _finishVerticalDrag(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final close =
        _verticalOffset > 46 || (velocity > 520 && _verticalOffset > 0);
    final expand =
        _verticalOffset < -44 || (velocity < -500 && _verticalOffset < 0);

    if (close) {
      setState(() {
        _dismissed = true;
        _fingerDown = false;
        _horizontalOffset = 0;
        _verticalOffset = 0;
      });
      unawaited(
        attempt(
          context,
          widget.app.playback.stop,
          error: playbackError,
        ),
      );
      return;
    }

    _resetVerticalDrag();
    if (expand && !_opening) unawaited(_open());
  }

  void _startHorizontalDrag(DragStartDetails _) => setState(() {
    _fingerDown = true;
    _horizontalOffset = 0;
    _verticalOffset = 0;
  });

  void _resetHorizontalDrag() => setState(() {
    _fingerDown = false;
    _horizontalOffset = 0;
    _verticalOffset = 0;
  });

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
    _resetHorizontalDrag();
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
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      final visible = item != null && !_dismissed;
      return AnimatedSize(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        alignment: Alignment.bottomCenter,
        child: AnimatedSwitcher(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 380),
          reverseDuration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 250),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, .16),
                  end: Offset.zero,
                ).animate(curved),
                child: ScaleTransition(
                  scale: Tween<double>(begin: .965, end: 1).animate(curved),
                  child: child,
                ),
              ),
            );
          },
          child: !visible
              ? const SizedBox(
                  key: ValueKey('mini-player-empty'),
                  width: double.infinity,
                )
              : GestureDetector(
                key: const ValueKey('mini-player-visible'),
                behavior: HitTestBehavior.translucent,
                onVerticalDragStart: _startVerticalDrag,
                onVerticalDragUpdate: _updateVerticalDrag,
                onVerticalDragEnd: _finishVerticalDrag,
                onVerticalDragCancel: _resetVerticalDrag,
                onHorizontalDragStart: _startHorizontalDrag,
                onHorizontalDragUpdate: _updateHorizontalDrag,
                onHorizontalDragEnd: _finishHorizontalDrag,
                onHorizontalDragCancel: _resetHorizontalDrag,
                child: AnimatedContainer(
                  duration:
                      _fingerDown || MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 165),
                  curve: Curves.easeOutCubic,
                  transform: Matrix4.translationValues(
                    0,
                    _verticalOffset.clamp(0.0, 150.0) * .72,
                    0,
                  ),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 4, end: 23),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 420),
                    curve: Curves.easeOutCubic,
                    builder: (context, radius, child) => ClipRRect(
                      borderRadius: BorderRadius.circular(radius),
                      child: child,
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
                                      child: ClipRect(
                                        child: AnimatedContainer(
                                          duration:
                                              _fingerDown ||
                                                  MediaQuery.disableAnimationsOf(
                                                    context,
                                                  )
                                              ? Duration.zero
                                              : const Duration(
                                                  milliseconds: 165,
                                                ),
                                          curve: Curves.easeOutCubic,
                                          transform: Matrix4.translationValues(
                                            _horizontalOffset,
                                            0,
                                            0,
                                          ),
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
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        item.title,
                                                        maxLines: 1,
                                                        overflow:
                                                            TextOverflow.ellipsis,
                                                        style: context
                                                            .type
                                                            .titleMedium,
                                                      ),
                                                      Text(
                                                        context.artist(
                                                          item.artist,
                                                        ),
                                                        maxLines: 1,
                                                        overflow:
                                                            TextOverflow.ellipsis,
                                                        style: context
                                                            .type
                                                            .bodySmall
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
  double _dragDistance = 0;
  MediaItem? _gestureItem;
  AppController get app => widget.app;

  void _dragStart(DragStartDetails _) {
    _dragDistance = 0;
    _gestureItem = app.playback.mediaItem.value;
    final route = ModalRoute.of(context);
    _dragRoute = route is _PlayerRoute && route.canDrag ? route : null;
  }

  void _dragUpdate(DragUpdateDetails details) {
    _dragDistance += details.delta.dy;
    _dragRoute?.dragBy(details.delta.dy / MediaQuery.sizeOf(context).height);
  }

  void _dragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final item = _gestureItem;
    final openLyricsForGesture =
        _dragDistance < -48 ||
        (_dragDistance < -12 && velocity < -520);
    final route = _dragRoute;
    _dragRoute = null;
    _gestureItem = null;
    _dragDistance = 0;

    if (openLyricsForGesture) {
      route?.settle(0, cancel: true);
      if (item != null) unawaited(openLyrics(context, app, item));
      return;
    }
    route?.settle(velocity);
  }

  void _settle(double velocity, {bool cancel = false}) {
    final route = _dragRoute;
    _dragRoute = null;
    _gestureItem = null;
    _dragDistance = 0;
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
        final previousTrack = app.playback.previousTrack;
        final nextTrack = app.playback.nextTrack;
        return RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _Atmosphere(path: path),
              PositionedDirectional(
                top: 0,
                start: 0,
                end: 0,
                height: MediaQuery.paddingOf(context).top + 72,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: .52),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                bottom: 0,
                start: 0,
                end: 0,
                height: MediaQuery.paddingOf(context).bottom + 82,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: .62),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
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
                                            borderRadius:
                                                BorderRadius.circular(24),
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
                                            onTap: () => openLyrics(
                                              context,
                                              app,
                                              item,
                                            ),
                                            child: Semantics(
                                              button: true,
                                              label: context.t('Open lyrics'),
                                              child: Hero(
                                                tag: _artHero,
                                                child: _QueueSwipeArtwork(
                                                  itemId: item.id,
                                                  path: path,
                                                  side: side,
                                                  previousPath:
                                                      previousTrack?.artworkPath,
                                                  nextPath:
                                                      nextTrack?.artworkPath,
                                                  hasPrevious:
                                                      previousTrack != null,
                                                  hasNext: nextTrack != null,
                                                  onPrevious: () => attempt(
                                                    context,
                                                    app.playback.skipToPreviousTrack,
                                                    error: playbackError,
                                                  ),
                                                  onNext: () => attempt(
                                                    context,
                                                    app.playback.skipToNext,
                                                    error: playbackError,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    GestureDetector(
                                      onVerticalDragStart: _dragStart,
                                      onVerticalDragUpdate: _dragUpdate,
                                      onVerticalDragEnd: _dragEnd,
                                      onVerticalDragCancel: () =>
                                          _settle(0, cancel: true),
                                      child: _LyricsHint(app: app, item: item),
                                    ),
                                    const SizedBox(height: 8),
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
                                      blur: true,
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
                                    const SizedBox(height: 8),
                                    Row(
                                      textDirection: TextDirection.ltr,
                                      children: [
                                        Expanded(
                                          child: LiquidAction.icon(
                                            onPressed: () => openQueue(context, app),
                                            label: Text(context.t('Queue')),
                                            icon: const Icon(Icons.queue_music_rounded),
                                            secondary: true,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: LiquidAction.icon(
                                            onPressed: () => openAudioEffects(context, app),
                                            label: Text(context.t('Audio effects')),
                                            icon: const Icon(Icons.equalizer_rounded),
                                            secondary: true,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 7),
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
          SizedBox(
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 210),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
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
                  ],
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: LiquidIcon.filledTonal(
                    tooltip: context.t('Collapse player'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: _PlayerOptionsMenu(app: app, item: item),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _QueueSwipeArtwork extends StatefulWidget {
  const _QueueSwipeArtwork({
    required this.itemId,
    required this.path,
    required this.side,
    required this.previousPath,
    required this.nextPath,
    required this.hasPrevious,
    required this.hasNext,
    required this.onPrevious,
    required this.onNext,
  });

  final String itemId;
  final String? path;
  final double side;
  final String? previousPath;
  final String? nextPath;
  final bool hasPrevious;
  final bool hasNext;
  final Future<void> Function() onPrevious;
  final Future<void> Function() onNext;

  @override
  State<_QueueSwipeArtwork> createState() => _QueueSwipeArtworkState();
}

class _QueueSwipeArtworkState extends State<_QueueSwipeArtwork>
    with SingleTickerProviderStateMixin {
  static const double _coverGap = 14;

  double get _travelDistance => widget.side + _coverGap;

  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  Animation<double>? _offsetMotion;
  double _dragOffset = 0;
  bool _dragging = false;
  int _motionRevision = 0;

  double get _visibleOffset => _offsetMotion?.value ?? _dragOffset;

  @override
  void didUpdateWidget(covariant _QueueSwipeArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemId != widget.itemId) {
      _motionRevision++;
      _motion.stop(canceled: false);
      _offsetMotion = null;
      _dragOffset = 0;
      _dragging = false;
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  void _startDrag(DragStartDetails _) {
    _motionRevision++;
    _motion.stop(canceled: false);
    setState(() {
      _offsetMotion = null;
      _dragOffset = 0;
      _dragging = true;
    });
  }

  void _updateDrag(DragUpdateDetails details) {
    if (!_dragging) return;
    final proposed = _dragOffset + details.delta.dx;

    // Do not move into an empty side of the queue.
    if ((proposed < 0 && !widget.hasNext) ||
        (proposed > 0 && !widget.hasPrevious)) {
      setState(() => _dragOffset = 0);
      return;
    }

    setState(() {
      _dragOffset = proposed
          .clamp(-_travelDistance * 1.08, _travelDistance * 1.08)
          .toDouble();
    });
  }

  Future<void> _endDrag(DragEndDetails details) async {
    if (!_dragging) return;

    final offset = _dragOffset;
    final velocity = details.primaryVelocity ?? 0;
    final isNext = offset < 0;
    final hasNeighbour = isNext ? widget.hasNext : widget.hasPrevious;
    final distance = offset.abs();
    final crossedDistance = distance >= widget.side * .34;
    final fastSwipe =
        distance >= widget.side * .16 &&
        velocity * offset > 0 &&
        velocity.abs() >= 680;
    final commit = hasNeighbour && (crossedDistance || fastSwipe);
    final itemId = widget.itemId;

    setState(() => _dragging = false);

    if (!commit) {
      await _animateTo(0);
      return;
    }

    await _animateTo(isNext ? -_travelDistance : _travelDistance);
    if (!mounted || widget.itemId != itemId) return;

    if (isNext) {
      await widget.onNext();
    } else {
      await widget.onPrevious();
    }

    // If playback could not move (for example, the queue changed mid-gesture),
    // bring the current artwork back instead of leaving it off-screen.
    if (mounted && widget.itemId == itemId) {
      await _animateTo(0);
    }
  }

  void _cancelDrag() {
    if (!_dragging && _visibleOffset.abs() < 1) return;
    setState(() => _dragging = false);
    unawaited(_animateTo(0));
  }

  Future<void> _animateTo(double target) async {
    if (!mounted) return;
    final revision = ++_motionRevision;
    final start = _visibleOffset;
    _motion.stop(canceled: false);
    _dragOffset = start;
    _offsetMotion = Tween<double>(
      begin: start,
      end: target,
    ).animate(CurvedAnimation(parent: _motion, curve: Curves.easeOutCubic));
    _motion.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    await _motion.forward(from: 0);
    if (!mounted || revision != _motionRevision) return;
    setState(() {
      _dragOffset = target;
      _offsetMotion = null;
    });
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onHorizontalDragStart: _startDrag,
    onHorizontalDragUpdate: _updateDrag,
    onHorizontalDragEnd: _endDrag,
    onHorizontalDragCancel: _cancelDrag,
    child: ClipRect(
      child: AnimatedBuilder(
        animation: _motion,
        builder: (context, _) {
          final offset = _visibleOffset;
          final showNext = offset < 0;
          final hasNeighbour = showNext
              ? widget.hasNext
              : widget.hasPrevious;
          final neighbourPath = showNext
              ? widget.nextPath
              : widget.previousPath;
          final neighbourOffset = showNext
              ? _travelDistance + offset
              : -_travelDistance + offset;

          return Stack(
            fit: StackFit.expand,
            children: [
              if (hasNeighbour)
                Positioned.fill(
                  child: Transform.translate(
                    offset: Offset(neighbourOffset, 0),
                    child: Artwork(
                      path: neighbourPath,
                      decodeSize: 820,
                      radius: 24,
                    ),
                  ),
                ),
              Positioned.fill(
                child: Transform.translate(
                  offset: Offset(offset, 0),
                  child: Artwork(
                    key: ValueKey(widget.itemId),
                    path: widget.path,
                    decodeSize: 820,
                    radius: 24,
                  ),
                ),
              ),
            ],
          );
        },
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
          if (path != null)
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
    ],
  );
}

class _LyricsHint extends StatelessWidget {
  const _LyricsHint({required this.app, required this.item});
  final AppController app;
  final MediaItem item;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: context.t('Swipe up or tap to see the lyrics'),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => openLyrics(context, app, item),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.keyboard_arrow_up_rounded,
              size: 20,
              color: context.colors.primary,
            ),
            Text(
              context.t('Swipe up or tap to see the lyrics'),
              style: context.type.labelSmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PlayerOptionsMenu extends StatelessWidget {
  const _PlayerOptionsMenu({required this.app, required this.item});
  final AppController app;
  final MediaItem? item;

  Track? _currentTrack() {
    final currentItem = item;
    if (currentItem == null) return null;
    return app.tracks
            .where((track) => track.id == currentItem.id)
            .firstOrNull ??
        app.playback.currentQueue
            .where((track) => track.id == currentItem.id)
            .firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final track = _currentTrack();
    final canUseFile = track?.available == true;
    return PopupMenuButton<String>(
      tooltip: context.t('More options'),
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (value) async {
        final current = track;
        switch (value) {
          case 'setAs':
            if (current == null || !current.available) return;
            final choice = await options<String>(context, context.t('Set as'), [
              (
                value: 'ringtone',
                label: context.t('Ringtone'),
                icon: Icons.call_rounded,
                selected: false,
              ),
              (
                value: 'notification',
                label: context.t('Notification'),
                icon: Icons.notifications_active_outlined,
                selected: false,
              ),
            ]);
            if (!context.mounted || choice == null) return;
            await _runTrackPlatformAction(
              context,
              current,
              choice == 'ringtone' ? 'setAsRingtone' : 'setAsNotification',
            );
          case 'share':
            if (current != null && current.available) {
              await _runTrackPlatformAction(context, current, 'shareTrack');
            }
          case 'delete':
            if (current != null && current.available) {
              await _deleteCurrentTrack(context, app, current);
            }
          case 'details':
            if (current != null) _showTrackDetails(context, current);
          case 'speed':
            openSpeed(context, app);
          case 'editMetadata':
            if (current != null && current.available) {
              unawaited(editTrackMetadata(context, app, current));
            }
          case 'track':
            if (current != null) trackMenu(context, app, current);
        }
      },
      itemBuilder: (context) => [
        if (canUseFile)
          PopupMenuItem(
            value: 'setAs',
            child: _MenuOption(icon: Icons.music_note_rounded, label: 'Set as'),
          ),
        if (canUseFile)
          PopupMenuItem(
            value: 'share',
            child: _MenuOption(icon: Icons.share_rounded, label: 'Share'),
          ),
        if (track != null)
          PopupMenuItem(
            value: 'details',
            child: _MenuOption(
              icon: Icons.info_outline_rounded,
              label: 'Track details',
            ),
          ),
        if (canUseFile)
          PopupMenuItem(
            value: 'delete',
            child: _MenuOption(
              icon: Icons.delete_outline_rounded,
              label: 'Delete',
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'speed',
          child: _MenuOption(icon: Icons.speed_rounded, label: 'Playback speed'),
        ),
        if (canUseFile)
          PopupMenuItem(
            value: 'editMetadata',
            child: _MenuOption(
              icon: Icons.edit_note_rounded,
              label: 'Edit metadata',
            ),
          ),
        if (track != null)
          PopupMenuItem(
            value: 'track',
            child: _MenuOption(
              icon: Icons.more_horiz_rounded,
              label: 'Track options',
            ),
          ),
      ],
    );
  }
}

Future<void> _runTrackPlatformAction(
  BuildContext context,
  Track track,
  String method,
) async {
  try {
    final success = await _trackActions.invokeMethod<bool>(method, {
      'location': track.playbackLocation,
      'displayName': track.fileName ?? track.title,
    });
    if (!context.mounted || success != true) return;
    if (method == 'setAsRingtone') {
      feedback(context, context.t('Ringtone updated'));
    } else if (method == 'setAsNotification') {
      feedback(context, context.t('Notification sound updated'));
    }
  } on PlatformException catch (error) {
    if (context.mounted) {
      feedback(
        context,
        error.message ?? context.t('The action could not be completed.'),
      );
    }
  } on MissingPluginException {
    if (context.mounted) {
      feedback(context, context.t('This action is not available on this device.'));
    }
  }
}

Future<void> _deleteCurrentTrack(
  BuildContext context,
  AppController app,
  Track track,
) async {
  final accepted = await confirm(
    context,
    context.t('Delete this track?'),
    context.t(
      'The audio file will be permanently deleted from this device and removed from your Auralis library and playlists.',
    ),
    context.t('Delete'),
  );
  if (!context.mounted || !accepted) return;

  try {
    final wasPlaying = app.playback.mediaItem.value?.id == track.id &&
        app.playback.player.playing;
    if (wasPlaying) await app.playback.pause();

    final deleted = await _trackActions.invokeMethod<bool>('deleteTrack', {
      'location': track.playbackLocation,
    });

    if (deleted == true) {
      await app.deleteTrack(track);
      if (context.mounted) {
        feedback(context, context.t('Track deleted'));
      }
    } else if (wasPlaying && app.playback.mediaItem.value?.id == track.id) {
      await app.playback.play();
    }
  } on PlatformException catch (error) {
    if (app.playback.mediaItem.value?.id == track.id &&
        !app.playback.player.playing) {
      await app.playback.play();
    }
    if (context.mounted) {
      feedback(
        context,
        error.message ?? context.t('The track could not be deleted.'),
      );
    }
  } on MissingPluginException {
    if (context.mounted) {
      feedback(context, context.t('The track could not be deleted.'));
    }
  }
}

void _showTrackDetails(BuildContext context, Track track) {
  final details = <(String, String)>[
    ('Track title', track.title),
    ('Artist', track.artist),
    ('Album', track.album),
    if (track.albumArtist?.isNotEmpty == true)
      ('Album artist', track.albumArtist!),
    if (track.genre?.isNotEmpty == true) ('Genre', track.genre!),
    if (track.trackNumber != null)
      ('Track number', context.digits(track.trackNumber!)),
    ('Duration', context.time(track.duration)),
    if (track.fileName?.isNotEmpty == true) ('File name', track.fileName!),
    ('Availability', context.t(track.available ? 'Available' : 'File unavailable')),
  ];

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Glass(
        radius: 26,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.t('Track details'),
                      style: context.type.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: context.t('Close'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox.square(
                    dimension: 68,
                    child: Artwork(path: track.artworkPath, radius: 14),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      track.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final (label, value) in details)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 112,
                        child: Text(
                          context.t(label),
                          style: context.muted,
                        ),
                      ),
                      Expanded(
                        child: SelectableText(value),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _MenuOption extends StatelessWidget {
  const _MenuOption({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [Icon(icon), const SizedBox(width: 12), Text(context.t(label))],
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
    final textScaler = MediaQuery.textScalerOf(context);

    return LayoutBuilder(
      builder: (context, bounds) {
        final viewportWidth = bounds.maxWidth.isFinite
            ? bounds.maxWidth
            : MediaQuery.sizeOf(context).width;

        Widget titleText({required TextOverflow overflow}) => Text(
          title,
          style: style,
          textDirection: direction,
          textScaler: textScaler,
          maxLines: 1,
          softWrap: false,
          overflow: overflow,
        );

        if (title.isEmpty || viewportWidth <= 0) {
          return ConstrainedBox(
            constraints: BoxConstraints(maxWidth: viewportWidth),
            child: titleText(overflow: TextOverflow.ellipsis),
          );
        }

        final painter = TextPainter(
          text: TextSpan(text: title, style: style),
          textDirection: direction,
          textScaler: textScaler,
          maxLines: 1,
        )..layout();
        final textWidth = painter.width;
        final textHeight = painter.height;
        painter.dispose();

        if (MediaQuery.disableAnimationsOf(context) ||
            textWidth <= viewportWidth + 1) {
          return SizedBox(
            width: viewportWidth,
            height: textHeight,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: titleText(overflow: TextOverflow.ellipsis),
            ),
          );
        }

        return _MarqueeMotion(
          key: ValueKey((title, viewportWidth, textWidth, direction)),
          title: title,
          style: style,
          direction: direction,
          textScaler: textScaler,
          viewportWidth: viewportWidth,
          textWidth: textWidth,
          textHeight: textHeight,
          label: title,
        );
      },
    );
  }
}

class _MarqueeMotion extends StatefulWidget {
  const _MarqueeMotion({
    required this.title,
    required this.style,
    required this.direction,
    required this.textScaler,
    required this.viewportWidth,
    required this.textWidth,
    required this.textHeight,
    required this.label,
    super.key,
  });

  final String title;
  final TextStyle style;
  final TextDirection direction;
  final TextScaler textScaler;
  final double viewportWidth;
  final double textWidth;
  final double textHeight;
  final String label;

  @override
  State<_MarqueeMotion> createState() => _MarqueeMotionState();
}

class _MarqueeMotionState extends State<_MarqueeMotion>
    with SingleTickerProviderStateMixin {
  static const double _gap = 48;
  static const double _pixelsPerSecond = 36;
  static const int _startPauseMilliseconds = 1100;
  static const int _endPauseMilliseconds = 800;

  double get _distance => widget.textWidth + _gap;

  late final int _travelMilliseconds = (_distance * 1000 /
          _pixelsPerSecond)
      .round()
      .clamp(1200, 120000);

  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds:
          _startPauseMilliseconds + _travelMilliseconds + _endPauseMilliseconds,
    ),
  )..repeat();

  late final Animation<double> _progress = TweenSequence<double>([
    TweenSequenceItem(
      tween: ConstantTween(0.0),
      weight: _startPauseMilliseconds.toDouble(),
    ),
    TweenSequenceItem(
      tween: Tween<double>(begin: 0, end: 1),
      weight: _travelMilliseconds.toDouble(),
    ),
    TweenSequenceItem(
      tween: ConstantTween(1.0),
      weight: _endPauseMilliseconds.toDouble(),
    ),
  ]).animate(_motion);

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  Widget _textCopy() => SizedBox(
    width: widget.textWidth,
    height: widget.textHeight,
    child: Text(
      widget.title,
      style: widget.style,
      textDirection: widget.direction,
      textScaler: widget.textScaler,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
    ),
  );

  @override
  Widget build(BuildContext context) {
    // RTL titles start at the right edge; LTR titles start at the left edge.
    // The row itself stays LTR so the duplicate always follows the first copy.
    final initialOffset = widget.direction == TextDirection.rtl
        ? widget.viewportWidth - widget.textWidth
        : 0.0;

    return Semantics(
      label: widget.label,
      child: ClipRect(
        child: SizedBox(
          width: widget.viewportWidth,
          height: widget.textHeight,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: 0,
            maxWidth: double.infinity,
            minHeight: widget.textHeight,
            maxHeight: widget.textHeight,
            child: AnimatedBuilder(
              animation: _progress,
              child: RepaintBoundary(
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    textDirection: TextDirection.ltr,
                    children: [
                      _textCopy(),
                      const SizedBox(width: _gap),
                      _textCopy(),
                    ],
                  ),
                ),
              ),
              builder: (context, child) => Transform.translate(
                offset: Offset(
                  initialOffset - _distance * _progress.value,
                  0,
                ),
                child: child,
              ),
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
        transitionBuilder: (child, animation) {
          final motion = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return SlideTransition(
            position: motion.drive(
              Tween(begin: const Offset(0, .08), end: Offset.zero),
            ),
            child: ScaleTransition(
              scale: motion.drive(Tween(begin: .88, end: 1.0)),
              child: child,
            ),
          );
        },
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
          return RepaintBoundary(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Column(
                children: [
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: widget.compact ? 3 : 4,
                      thumbShape: RoundSliderThumbShape(
                        enabledThumbRadius: widget.compact ? 5 : 8,
                      ),
                      overlayShape: RoundSliderOverlayShape(
                        overlayRadius: widget.compact ? 18 : 30,
                      ),
                    ),
                    child: Slider(
                      padding: EdgeInsets.symmetric(
                        horizontal: widget.compact ? 12 : 0,
                        vertical: widget.compact ? 17 : 28,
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
            style: IconButton.styleFrom(
              overlayColor: Colors.transparent,
              splashFactory: NoSplash.splashFactory,
            ),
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

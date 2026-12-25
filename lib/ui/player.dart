import 'dart:async';
import 'dart:math' as math;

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
import 'system_volume_button.dart';

const _artHero = 'auralis-current-artwork';
const _trackActions = MethodChannel('dev.auralis.auralis/track_actions');

Future<void> _openPlayer(BuildContext context, AppController app) =>
    Navigator.of(
      context,
    ).push<void>(_PlayerRoute(app, MediaQuery.disableAnimationsOf(context)));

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

  void settle(
    double velocity, {
    bool cancel = false,
    double dismissThreshold = .76,
  }) {
    final motion = controller!;
    if (!cancel &&
        isCurrent &&
        (motion.value < dismissThreshold ||
            (motion.value < .98 && velocity > 600)) &&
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
    _verticalOffset = (_verticalOffset + details.delta.dy).clamp(-220.0, 220.0);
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
        attempt(context, widget.app.playback.stop, error: playbackError),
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

  Widget _miniAction(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
    Color? color,
  }) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(icon),
    iconSize: 20,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 33, height: 40),
    style: IconButton.styleFrom(
      foregroundColor: color ?? Theme.of(context).colorScheme.onSurface,
      backgroundColor: Colors.transparent,
      overlayColor: Theme.of(context).colorScheme.primary.withValues(alpha: .10),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    ),
  );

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
            : const Duration(milliseconds: 190),
        curve: Curves.easeOutCubic,
        alignment: Alignment.bottomCenter,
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
                  child: Glass(
                    radius: 22,
                    role: GlassRole.miniPlayer,
                    elevation: true,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(7, 6, 6, 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Semantics(
                                  button: true,
                                  hint: context.t('Open player'),
                                  child: LiquidPress(
                                    radius: 13,
                                    onTap: _open,
                                    child: ClipRect(
                                      child: AnimatedContainer(
                                        duration:
                                            _fingerDown ||
                                                MediaQuery.disableAnimationsOf(
                                                  context,
                                                )
                                            ? Duration.zero
                                            : const Duration(milliseconds: 165),
                                        curve: Curves.easeOutCubic,
                                        transform: Matrix4.translationValues(
                                          _horizontalOffset,
                                          0,
                                          0,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 2,
                                            vertical: 3,
                                          ),
                                          child: Row(
                                            children: [
                                              SizedBox.square(
                                                dimension: MediaQuery.sizeOf(context).width < 360
                                                    ? 38
                                                    : 42,
                                                child: ClipRRect(
                                                  borderRadius: BorderRadius.circular(10),
                                                  child: Hero(
                                                    tag: _artHero,
                                                    child: Artwork(
                                                      path: artworkPath(item.artUri),
                                                      decodeSize: 160,
                                                      radius: 10,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Column(
                                                  mainAxisSize: MainAxisSize.min,
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    _MarqueeTitle(
                                                      title: item.title,
                                                      textStyle: context.type.titleSmall
                                                          ?.copyWith(
                                                            fontWeight: FontWeight.w700,
                                                            height: 1.15,
                                                          ),
                                                    ),
                                                    const SizedBox(height: 1),
                                                    _MarqueeTitle(
                                                      title: context.artist(item.artist),
                                                      textStyle: context.type.bodySmall
                                                          ?.copyWith(
                                                            color: context.colors.onSurfaceVariant,
                                                            height: 1.1,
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
                              const SizedBox(width: 2),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _miniAction(
                                      context,
                                      tooltip: context.t('Previous'),
                                      icon: Icons.skip_previous_rounded,
                                      onPressed: () => attempt(
                                        context,
                                        widget.app.playback.skipToPrevious,
                                        error: playbackError,
                                      ),
                                    ),
                                    _PlayButton(app: widget.app, mini: true),
                                    _miniAction(
                                      context,
                                      tooltip: context.t('Next'),
                                      icon: Icons.skip_next_rounded,
                                      onPressed: () => attempt(
                                        context,
                                        widget.app.playback.skipToNext,
                                        error: playbackError,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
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
      );
    },
  );
}

class LandscapeNowPlayingPane extends StatefulWidget {
  const LandscapeNowPlayingPane({
    required this.app,
    required this.collapsed,
    required this.onToggleCollapsed,
    super.key,
  });

  final AppController app;
  final bool collapsed;
  final VoidCallback onToggleCollapsed;

  @override
  State<LandscapeNowPlayingPane> createState() =>
      _LandscapeNowPlayingPaneState();
}

class _LandscapeNowPlayingPaneState extends State<LandscapeNowPlayingPane> {
  double _horizontalDragDistance = 0;

  AppController get app => widget.app;
  bool get collapsed => widget.collapsed;
  VoidCallback get onToggleCollapsed => widget.onToggleCollapsed;

  Widget _action(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
    Color? color,
    double size = 23,
    double hitbox = 52,
  }) => LiquidIcon(
    tooltip: context.t(tooltip),
    onPressed: onPressed,
    icon: Icon(icon, color: color),
    iconSize: size,
    size: hitbox,
  );

  Widget _toolbarAction(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
    Color? color,
    double size = 26,
  }) => LiquidIcon(
    tooltip: context.t(tooltip),
    onPressed: onPressed,
    icon: Icon(icon, color: color),
    iconSize: size,
    size: 56,
  );

  Widget _favoriteAction(BuildContext context, MediaItem item) =>
      ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final track = app.tracks
              .where((track) => track.id == item.id)
              .firstOrNull;
          if (track == null) {
            return const SizedBox(width: 48, height: 48);
          }
          return _toolbarAction(
            context,
            tooltip: track.favorite ? 'Remove favorite' : 'Add to favorites',
            icon: track.favorite
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            color: track.favorite
                ? context.colors.primary
                : context.colors.onSurface,
            onPressed: () =>
                attempt(context, () => app.toggleFavorite(track)),
          );
        },
      );

  Widget _collapsed(BuildContext context, MediaItem? item) => Glass(
    radius: 25,
    role: GlassRole.floating,
    elevation: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _action(
            context,
            tooltip: 'Open player',
            icon: Icons.chevron_right_rounded,
            onPressed: onToggleCollapsed,
            size: 30,
            hitbox: 60,
          ),
          if (item != null) ...[
            const SizedBox(height: 8),
            SizedBox.square(
              dimension: 52,
              child: LiquidPress(
                radius: 14,
                onTap: () => _openPlayer(context, app),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Hero(
                    tag: _artHero,
                    child: Artwork(
                      path: artworkPath(item.artUri),
                      decodeSize: 160,
                      radius: 14,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _PlayButton(app: app, mini: true),
          ],
        ],
      ),
    ),
  );

  Widget _expanded(BuildContext context, MediaItem? item) {
    if (item == null) {
      return Glass(
        radius: 28,
        role: GlassRole.floating,
        elevation: true,
        child: Column(
          children: [
            _header(context, null),
            Expanded(
              child: BlankState(
                icon: Icons.headphones_rounded,
                title: context.t('Nothing playing'),
                detail: context.t(
                  'Pick a song from your library to start listening.',
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Glass(
      radius: 28,
      role: GlassRole.floating,
      elevation: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(context, item),
            const SizedBox(height: 7),
            Expanded(
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final coverSide = math.min(
                    136.0,
                    bounds.maxHeight * .40,
                  ).clamp(64.0, 136.0).toDouble();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: coverSide,
                        child: Row(
                          children: [
                            SizedBox.square(
                              dimension: coverSide,
                              child: Semantics(
                                button: true,
                                label: context.t('Open player'),
                                child: LiquidPress(
                                  radius: 17,
                                  onTap: () => _openPlayer(context, app),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(17),
                                    child: Hero(
                                      tag: _artHero,
                                      child: Artwork(
                                        path: artworkPath(item.artUri),
                                        radius: 17,
                                        decodeSize: 360,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _MarqueeTitle(
                                    key: ValueKey(item.id),
                                    title: item.title,
                                    textStyle: context.type.titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          height: 1.16,
                                        ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    context.artist(item.artist),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.type.bodySmall?.copyWith(
                                      color: context.colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          children: [
                            Expanded(
                              child: Center(
                                child: _toolbarAction(
                                  context,
                                  tooltip: 'Audio effects',
                                  icon: Icons.equalizer_rounded,
                                  onPressed: () => openAudioEffects(context, app),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Center(
                                child: _toolbarAction(
                                  context,
                                  tooltip: 'Playback speed',
                                  icon: Icons.speed_rounded,
                                  onPressed: () => openSpeed(context, app),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Center(child: _favoriteAction(context, item)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Expanded(
                        child: Center(
                          child: _Timeline(
                            key: ValueKey('landscape-${item.id}'),
                            app: app,
                            item: item,
                            compact: true,
                            showTimeLabels: true,
                          ),
                        ),
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          children: [
                            Expanded(child: Center(child: _PlaybackModeButton(app: app))),
                            Expanded(
                              child: LiquidIcon(
                                tooltip: context.t('Previous'),
                                onPressed: () => attempt(
                                  context,
                                  app.playback.skipToPrevious,
                                  error: playbackError,
                                ),
                                iconSize: 27,
                                icon: const Icon(Icons.skip_previous_rounded),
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
                                iconSize: 27,
                                icon: const Icon(Icons.skip_next_rounded),
                              ),
                            ),
                            Expanded(
                              child: LiquidIcon(
                                tooltip: context.t('Queue'),
                                onPressed: () => openQueue(context, app),
                                iconSize: 24,
                                icon: const Icon(Icons.queue_music_rounded),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, MediaItem? item) => Row(
    children: [
      Icon(
        Icons.graphic_eq_rounded,
        color: context.colors.primary,
        size: 17,
      ),
      const SizedBox(width: 7),
      Expanded(
        child: Text(
          context.t('Now playing'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.type.labelLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: .25,
          ),
        ),
      ),
      if (item != null) ...[
        const SizedBox(width: 10),
        _action(
          context,
          tooltip: 'Lyrics',
          icon: Icons.lyrics_outlined,
          onPressed: () => openLyrics(context, app, item),
          size: 25,
          hitbox: 54,
        ),
      ],
      const SizedBox(width: 10),
      _action(
        context,
        tooltip: 'Collapse player',
        icon: Icons.chevron_left_rounded,
        onPressed: onToggleCollapsed,
        size: 28,
        hitbox: 54,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onHorizontalDragStart: (_) => _horizontalDragDistance = 0,
    onHorizontalDragUpdate: (details) {
      _horizontalDragDistance += details.delta.dx;
    },
    onHorizontalDragEnd: (details) {
      final distance = _horizontalDragDistance;
      final velocity = details.primaryVelocity ?? 0;
      final shouldCollapse = !collapsed &&
          (distance <= -48 || (distance <= -18 && velocity <= -420));
      final shouldExpand = collapsed &&
          (distance >= 48 || (distance >= 18 && velocity >= 420));
      _horizontalDragDistance = 0;
      if (shouldCollapse || shouldExpand) onToggleCollapsed();
    },
    onHorizontalDragCancel: () => _horizontalDragDistance = 0,
    child: StreamBuilder<MediaItem?>(
    stream: app.playback.mediaItem,
    initialData: app.playback.mediaItem.value,
    builder: (context, snapshot) => AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 210),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: SizedBox.expand(
        key: ValueKey(collapsed),
        child: collapsed
            ? _collapsed(context, snapshot.data)
            : _expanded(context, snapshot.data),
      ),
    ),
  ),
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
        _dragDistance < -48 || (_dragDistance < -12 && velocity < -520);
    final route = _dragRoute;
    _dragRoute = null;
    _gestureItem = null;
    _dragDistance = 0;

    if (openLyricsForGesture) {
      route?.settle(0, cancel: true);
      if (item != null) unawaited(openLyrics(context, app, item));
      return;
    }
    route?.settle(
      velocity,
      dismissThreshold: isLandscapePhoneLayout(context) ? .88 : .76,
    );
  }

  void _settle(double velocity, {bool cancel = false}) {
    final route = _dragRoute;
    _dragRoute = null;
    _gestureItem = null;
    _dragDistance = 0;
    route?.settle(velocity, cancel: cancel);
  }

  Widget _playerArtwork(
    BuildContext context,
    MediaItem item,
    String? path,
    Track? previousTrack,
    Track? nextTrack,
    double side,
  ) => SizedBox.square(
    dimension: side,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: context.colors.shadow.withValues(alpha: .26),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openLyrics(context, app, item),
        child: Semantics(
          button: true,
          label: context.t('Open lyrics'),
          child: Hero(
            tag: _artHero,
            child: _QueueSwipeArtwork(
              itemId: item.id,
              path: path,
              side: side,
              previousPath: previousTrack?.artworkPath,
              nextPath: nextTrack?.artworkPath,
              hasPrevious: previousTrack != null,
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
  );

  Widget _landscapeContent(
    BuildContext context, {
    required BoxConstraints bounds,
    required MediaItem item,
    required String? path,
    required Track? previousTrack,
    required Track? nextTrack,
  }) {
    final side = math.max(
      0.0,
      math.min(
        320.0,
        math.min(bounds.maxHeight - 18, bounds.maxWidth * .42),
      ),
    ).toDouble();
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 72, 8),
      child: Row(
        children: [
          Expanded(
            flex: 9,
            child: Center(
              child: _playerArtwork(
                context,
                item,
                path,
                previousTrack,
                nextTrack,
                side,
              ),
            ),
          ),
          const SizedBox(width: 22),
          Expanded(
            flex: 11,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _TrackInfo(app: app, item: item, compact: true),
                  _PlaybackWarning(app: app),
                  const SizedBox(height: 7),
                  _Timeline(
                    key: ValueKey(item.id),
                    app: app,
                    item: item,
                    compact: true,
                    showTimeLabels: true,
                  ),
                  const SizedBox(height: 4),
                  _PlayerTransportControls(app: app, compact: true),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }


  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onVerticalDragStart: _dragStart,
    onVerticalDragUpdate: _dragUpdate,
    onVerticalDragEnd: _dragEnd,
    onVerticalDragCancel: () => _settle(0, cancel: true),
    child: Scaffold(
    backgroundColor: context.colors.surfaceContainerLowest,
    body: ColoredBox(
      color: context.colors.surfaceContainerLowest,
      child: StreamBuilder<MediaItem?>(
        stream: app.playback.mediaItem,
        initialData: app.playback.mediaItem.value,
        builder: (context, snapshot) {
          final item = snapshot.data;
          final path = artworkPath(item?.artUri);
          final previousTrack = app.playback.previousTrack;
          final nextTrack = app.playback.nextTrack;
          return Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: SafeArea(
              child: Column(
                children: [
                  _header(context, item),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        if (item == null) {
                          return Padding(
                            padding: pageInsets,
                            child: Center(
                              child: BlankState(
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
                            ),
                          );
                        }

                        if (isLandscapePhoneLayout(context)) {
                          return _landscapeContent(
                            context,
                            bounds: bounds,
                            item: item,
                            path: path,
                            previousTrack: previousTrack,
                            nextTrack: nextTrack,
                          );
                        }

                        final compact = bounds.maxHeight < 590;
                        final horizontalPadding =
                            bounds.maxWidth < 360 ? 14.0 : 20.0;
                        return Padding(
                          padding: EdgeInsets.fromLTRB(
                            horizontalPadding,
                            compact ? 20 : 28,
                            horizontalPadding,
                            compact ? 4 : 8,
                          ),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 440),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Flexible(
                                    fit: FlexFit.loose,
                                    child: LayoutBuilder(
                                      builder: (context, artBounds) {
                                        final side = math.max(
                                          0.0,
                                          math.min(
                                            420.0,
                                            math.min(
                                              artBounds.maxWidth,
                                              artBounds.maxHeight,
                                            ),
                                          ),
                                        ).toDouble();
                                        return SizedBox(
                                          height: side,
                                          child: Center(
                                            child: _playerArtwork(
                                              context,
                                              item,
                                              path,
                                              previousTrack,
                                              nextTrack,
                                              side,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  SizedBox(height: compact ? 7 : 12),
                                  _TrackInfo(
                                    app: app,
                                    item: item,
                                    compact: compact,
                                  ),
                                  _PlaybackWarning(app: app),
                                  SizedBox(height: compact ? 6 : 10),
                                  _Timeline(
                                    key: ValueKey(item.id),
                                    app: app,
                                    item: item,
                                  ),
                                  SizedBox(height: compact ? 7 : 11),
                                  _PlayerTransportControls(app: app, compact: compact),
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
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: SafeArea(
                  left: false,
                  right: false,
                  child: const SystemVolumeButton(),
                ),
              ),
            ],
          );
        },
      ),
    ),
  ),
  );

  Widget _header(BuildContext context, MediaItem? item) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 12, 0),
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
          const SizedBox(height: 2),
          SizedBox(
            height: 40,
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
                  child: IconButton(
                    tooltip: context.t('Collapse player'),
                    onPressed: () => Navigator.pop(context),
                    iconSize: 35,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 48,
                      height: 48,
                    ),
                    style: IconButton.styleFrom(
                      foregroundColor: context.colors.onSurface,
                      backgroundColor: Colors.transparent,
                      overlayColor: Colors.transparent,
                    ),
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
  );
}

class _PlayerTransportControls extends StatelessWidget {
  const _PlayerTransportControls({
    required this.app,
    this.compact = false,
  });

  final AppController app;
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: compact ? 2 : 5),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Expanded(child: _PlaybackModeButton(app: app)),
          Expanded(
            child: LiquidIcon(
              tooltip: context.t('Previous'),
              onPressed: () => attempt(
                context,
                app.playback.skipToPrevious,
                error: playbackError,
              ),
              iconSize: 30,
              icon: const Icon(Icons.skip_previous_rounded),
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
              iconSize: 30,
              icon: const Icon(Icons.skip_next_rounded),
            ),
          ),
          Expanded(
            child: LiquidIcon(
              tooltip: context.t('Queue'),
              onPressed: () => openQueue(context, app),
              iconSize: 25,
              icon: const Icon(Icons.queue_music_rounded),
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
          final hasNeighbour = showNext ? widget.hasNext : widget.hasPrevious;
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

class _TrackInfo extends StatelessWidget {
  const _TrackInfo({
    required this.app,
    required this.item,
    this.compact = false,
  });

  final AppController app;
  final MediaItem item;
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      top: compact ? 1 : 4,
      bottom: compact ? 0 : 2,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MarqueeTitle(key: ValueKey(item.id), title: item.title),
        const SizedBox(height: 2),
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
        SizedBox(height: compact ? 0 : 2),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            children: [
              IconButton(
                tooltip: context.t('Audio effects'),
                onPressed: () => openAudioEffects(context, app),
                iconSize: 24,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 46,
                  height: 42,
                ),
                style: IconButton.styleFrom(
                  foregroundColor: context.colors.onSurfaceVariant,
                  backgroundColor: Colors.transparent,
                  overlayColor: Colors.transparent,
                ),
                icon: const Icon(Icons.equalizer_rounded),
              ),
              const Spacer(),
              IconButton(
                tooltip: context.t('Playback speed'),
                onPressed: () => openSpeed(context, app),
                iconSize: 23,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 46,
                  height: 42,
                ),
                style: IconButton.styleFrom(
                  foregroundColor: context.colors.onSurfaceVariant,
                  backgroundColor: Colors.transparent,
                  overlayColor: Colors.transparent,
                ),
                icon: const Icon(Icons.speed_rounded),
              ),
              const Spacer(),
              ListenableBuilder(
                listenable: app,
                builder: (context, _) {
                  final track = app.tracks
                      .where((track) => track.id == item.id)
                      .firstOrNull;
                  if (track == null) return const SizedBox(width: 46);
                  final active = track.favorite;

                  return IconButton(
                    tooltip: context.t(
                      active ? 'Remove favorite' : 'Add to favorites',
                    ),
                    onPressed: () =>
                        attempt(context, () => app.toggleFavorite(track)),
                    iconSize: 28,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 46,
                      height: 42,
                    ),
                    style: IconButton.styleFrom(
                      foregroundColor: active
                          ? context.colors.primary
                          : context.colors.onSurfaceVariant,
                      backgroundColor: Colors.transparent,
                      overlayColor: Colors.transparent,
                    ),
                    icon: AnimatedSwitcher(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutBack,
                        ),
                        child: FadeTransition(
                          opacity: animation,
                          child: child,
                        ),
                      ),
                      child: Icon(
                        active
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        key: ValueKey(active),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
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
      position: PopupMenuPosition.under,
      offset: const Offset(0, 14),
      elevation: 18,
      color: context.colors.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.black.withValues(alpha: .32),
      constraints: BoxConstraints(
        minWidth: 232,
        maxWidth: 276,
        maxHeight: isLandscapePhoneLayout(context)
            ? MediaQuery.sizeOf(context).height * .78
            : double.infinity,
      ),
      padding: EdgeInsets.zero,
      menuPadding: const EdgeInsets.symmetric(vertical: 7),
      popUpAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: Duration(milliseconds: 250),
              reverseDuration: Duration(milliseconds: 190),
            ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: context.colors.outlineVariant.withValues(alpha: .65),
        ),
      ),
      iconSize: 25,
      style: IconButton.styleFrom(
        foregroundColor: context.colors.onSurface,
        backgroundColor: Colors.transparent,
        overlayColor: Colors.transparent,
        padding: EdgeInsets.zero,
      ),
      icon: const Icon(Icons.more_horiz_rounded),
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
            height: 52,
            value: 'setAs',
            child: _MenuOption(icon: Icons.music_note_rounded, label: 'Set as'),
          ),
        if (canUseFile)
          PopupMenuItem(
            height: 52,
            value: 'share',
            child: _MenuOption(icon: Icons.share_rounded, label: 'Share'),
          ),
        if (track != null)
          PopupMenuItem(
            height: 52,
            value: 'details',
            child: _MenuOption(
              icon: Icons.info_outline_rounded,
              label: 'Track details',
            ),
          ),
        if (canUseFile)
          PopupMenuItem(
            height: 52,
            value: 'delete',
            child: _MenuOption(
              icon: Icons.delete_outline_rounded,
              label: 'Delete',
              danger: true,
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          height: 52,
          value: 'speed',
          child: _MenuOption(
            icon: Icons.speed_rounded,
            label: 'Playback speed',
          ),
        ),
        if (canUseFile)
          PopupMenuItem(
            height: 52,
            value: 'editMetadata',
            child: _MenuOption(
              icon: Icons.edit_note_rounded,
              label: 'Edit metadata',
            ),
          ),
        if (track != null)
          PopupMenuItem(
            height: 52,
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
      feedback(
        context,
        context.t('This action is not available on this device.'),
      );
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
    final wasPlaying =
        app.playback.mediaItem.value?.id == track.id &&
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
    (
      'Availability',
      context.t(track.available ? 'Available' : 'File unavailable'),
    ),
  ];

  sheet<void>(
    context,
    context.t('Track details'),
    (context, scrollController) => SingleChildScrollView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                    child: Text(context.t(label), style: context.muted),
                  ),
                  Expanded(child: SelectableText(value)),
                ],
              ),
            ),
        ],
      ),
    ),
    fraction: .68,
  );
}

class _MenuOption extends StatelessWidget {
  const _MenuOption({
    required this.icon,
    required this.label,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final iconColor = danger ? context.colors.error : context.colors.primary;
    final tint = danger ? context.colors.error : context.colors.primary;
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: tint.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(11),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 19, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            context.t(label),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.type.bodyMedium?.copyWith(
              color: danger ? context.colors.error : null,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _MarqueeTitle extends StatelessWidget {
  const _MarqueeTitle({required this.title, this.textStyle, super.key});
  final String title;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final style =
        textStyle ??
        DefaultTextStyle.of(context).style.merge(context.type.headlineSmall);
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

  late final int _travelMilliseconds = (_distance * 1000 / _pixelsPerSecond)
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
                offset: Offset(initialOffset - _distance * _progress.value, 0),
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
  const _PlayButton({
    required this.app,
    this.large = false,
    this.mini = false,
  });
  final AppController app;
  final bool large;
  final bool mini;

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
      final icon = busy
          ? SizedBox.square(
              dimension: large ? 26 : (mini ? 16 : 19),
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: large
                    ? context.colors.onPrimary
                    : context.colors.primary,
              ),
            )
          : completed
          ? const Icon(Icons.replay_rounded, key: ValueKey('replay'))
          : _MorphingPlayPauseIcon(
              playing: playing,
              size: large ? 34 : (mini ? 22 : 26),
              color: large ? context.colors.onPrimary : context.colors.onSurface,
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
            : const Duration(milliseconds: 230),
        reverseDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: Alignment.center,
          children: [
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        ),
        transitionBuilder: (child, animation) {
          final motion = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: motion,
            child: ScaleTransition(
              scale: Tween<double>(begin: .82, end: 1).animate(motion),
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
        iconSize: large ? 35 : (mini ? 23 : 28),
        size: large ? 60 : (mini ? 38 : 48),
        prominent: large,
      );
    },
  );
}

class _MorphingPlayPauseIcon extends StatelessWidget {
  const _MorphingPlayPauseIcon({
    required this.playing,
    required this.size,
    required this.color,
  });

  final bool playing;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(end: playing ? 0 : 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300),
    curve: Curves.easeInOutCubic,
    builder: (context, progress, _) => CustomPaint(
      size: Size.square(size),
      painter: _PlayPauseMorphPainter(progress: progress, color: color),
    ),
  );
}

class _PlayPauseMorphPainter extends CustomPainter {
  const _PlayPauseMorphPainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.clamp(0.0, 1.0).toDouble();
    canvas.save();
    canvas.scale(size.width / 36, size.height / 36);

    final leftWidth = 5 * (1 - t);
    final leftHeight = 24 * (1 - t * .18);
    if (leftWidth > .25) {
      final leftPaint = Paint()
        ..color = color.withValues(alpha: 1 - t)
        ..style = PaintingStyle.fill;
      final leftRect = Rect.fromLTWH(
        8 + t * 2,
        (36 - leftHeight) / 2,
        leftWidth,
        leftHeight,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(leftRect, const Radius.circular(1.5)),
        leftPaint,
      );
    }

    final left = 21 - 12 * t;
    final right = 26 + 4 * t;
    final inset = 12 * t;
    final shape = Path()
      ..moveTo(left, 6)
      ..lineTo(right, 6 + inset)
      ..lineTo(right, 30 - inset)
      ..lineTo(left, 30)
      ..close();
    canvas.drawPath(shape, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PlayPauseMorphPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _Timeline extends StatefulWidget {
  const _Timeline({
    required this.app,
    required this.item,
    this.compact = false,
    this.showTimeLabels = false,
    super.key,
  });
  final AppController app;
  final MediaItem item;
  final bool compact;
  final bool showTimeLabels;
  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  double? _scrub;
  bool _remaining = false;
  @override
  void didUpdateWidget(covariant _Timeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id) {
      _revision++;
      _scrub = null;
    }
  }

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
                      trackHeight: widget.compact
                          ? 3
                          : (_scrub == null ? 4 : 6),
                      thumbShape: RoundSliderThumbShape(
                        enabledThumbRadius: widget.compact ? 5 : 8,
                      ),
                      overlayShape: RoundSliderOverlayShape(
                        overlayRadius: widget.compact ? 27 : 34,
                      ),
                    ),
                    child: Slider(
                      padding: EdgeInsets.symmetric(
                        horizontal: widget.compact ? 12 : 0,
                        vertical: widget.compact ? 4 : 8,
                      ),
                      value: value,
                      max: max,
                      semanticFormatterCallback: (value) =>
                          context.time(Duration(milliseconds: value.round())),
                      onChangeStart: duration <= Duration.zero
                          ? null
                          : (start) => setState(() {
                              _revision++;
                              _scrub = start;
                            }),
                      onChanged: duration <= Duration.zero
                          ? null
                          : (value) => setState(() {
                              _revision++;
                              _scrub = value;
                            }),
                      onChangeEnd: duration <= Duration.zero ? null : _commit,
                    ),
                  ),
                  if (!widget.compact || widget.showTimeLabels)
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            context.time(
                              Duration(milliseconds: value.round()),
                            ),
                            style: _scrub == null
                                ? (widget.compact
                                      ? context.type.labelSmall?.copyWith(
                                          color: context.colors.onSurfaceVariant,
                                        )
                                      : context.muted)
                                : context.type.bodyMedium?.copyWith(
                                    color: context.colors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: duration <= Duration.zero
                                ? null
                                : () =>
                                    setState(() => _remaining = !_remaining),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 6,
                                horizontal: 4,
                              ),
                              child: Text(
                                _remaining && duration > Duration.zero
                                    ? '−${context.time(duration - Duration(milliseconds: value.round()))}'
                                    : context.time(duration),
                                style: widget.compact
                                    ? context.type.labelSmall?.copyWith(
                                        color: context.colors.onSurfaceVariant,
                                      )
                                    : context.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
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

class _PlaybackModeButton extends StatelessWidget {
  const _PlaybackModeButton({required this.app});

  final AppController app;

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
        final shuffle = current.$1 != AudioServiceShuffleMode.none;
        final repeat = current.$2;
        final mode = shuffle
            ? 'shuffle'
            : repeat == AudioServiceRepeatMode.one
            ? 'one'
            : repeat == AudioServiceRepeatMode.none
            ? 'off'
            : 'all';
        final active = mode != 'off';
        final label = context.t(switch (mode) {
          'shuffle' => 'Shuffle on',
          'one' => 'Repeat one',
          'all' => 'Repeat all',
          _ => 'Repeat off',
        });
        final icon = switch (mode) {
          'shuffle' => Icons.shuffle_rounded,
          'one' => Icons.repeat_one_rounded,
          _ => Icons.repeat_rounded,
        };

        return LiquidIcon(
          tooltip: label,
          onPressed: () => attempt(
            context,
            app.playback.cyclePlaybackMode,
          ),
          color: active
              ? context.colors.primary
              : context.colors.onSurfaceVariant,
          isSelected: active,
          iconSize: 26,
          icon: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 250),
            transitionBuilder: (child, animation) => RotationTransition(
              turns: Tween<double>(begin: -.08, end: 0).animate(
                CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutBack,
                ),
              ),
              child: ScaleTransition(
                scale: CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutBack,
                ),
                child: FadeTransition(opacity: animation, child: child),
              ),
            ),
            child: Icon(icon, key: ValueKey(mode)),
          ),
        );
      },
    );
  }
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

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
final ValueNotifier<bool> _artworkFlightActive = ValueNotifier(false);

Future<void> _openPlayer(
  BuildContext context,
  AppController app, {
  void Function(_PlayerRoute route)? onPushed,
}) {
  final artworkKey = GlobalKey();
  final route = _PlayerRoute(
    app,
    MediaQuery.disableAnimationsOf(context),
    artworkKey,
  );
  final result = Navigator.of(context).push<void>(route);
  onPushed?.call(route);
  return result;
}

class _PlayerRoute extends PageRouteBuilder<void> {
  _PlayerRoute(AppController app, bool reduced, this.artworkKey)
    : super(
        opaque: false,
        transitionDuration: reduced
            ? Duration.zero
            : const Duration(milliseconds: 300),
        reverseTransitionDuration: reduced
            ? Duration.zero
            : const Duration(milliseconds: 240),
        pageBuilder: (context, _, _) =>
            _Player(app: app, artworkKey: artworkKey),
        transitionsBuilder: (context, animation, _, child) => SlideTransition(
          position: animation.drive(
            Tween(begin: const Offset(0, 1), end: Offset.zero),
          ),
          child: child,
        ),
      );

  final GlobalKey artworkKey;

  Rect? artworkRect(RenderBox overlayBox) {
    final renderObject = artworkKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    final routePosition =
        renderObject.localToGlobal(Offset.zero, ancestor: overlayBox) &
        renderObject.size;
    final progress = controller?.value ?? 1.0;
    return routePosition.translate(0, overlayBox.size.height * (1 - progress));
  }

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
  final GlobalKey _artworkKey = GlobalKey();
  GlobalKey<_ArtworkFlightOverlayState> _flightKey =
      GlobalKey<_ArtworkFlightOverlayState>();
  OverlayEntry? _flightEntry;
  Rect? _sourceRect;
  String? _artworkPath;

  @override
  void dispose() {
    _flightEntry?.remove();
    _flightEntry?.dispose();
    _artworkFlightActive.value = false;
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

  RenderBox? _rootOverlayBox() {
    final object = Overlay.of(
      context,
      rootOverlay: true,
    ).context.findRenderObject();
    return object is RenderBox ? object : null;
  }

  void _startVerticalDrag(DragStartDetails _) {
    setState(() {
      _fingerDown = true;
      _horizontalOffset = 0;
      _verticalOffset = 0;
    });
    final overlayBox = _rootOverlayBox();
    final artworkObject = _artworkKey.currentContext?.findRenderObject();
    if (overlayBox == null || artworkObject is! RenderBox) return;
    final topLeft = artworkObject.localToGlobal(
      Offset.zero,
      ancestor: overlayBox,
    );
    _sourceRect = topLeft & artworkObject.size;
    _artworkPath = artworkPath(widget.app.playback.mediaItem.value?.artUri);
    _artworkFlightActive.value = true;
    _installFlightEntry(_sourceRect!);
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

  void _installFlightEntry(Rect rect) {
    _flightEntry?.remove();
    _flightEntry?.dispose();
    _flightKey = GlobalKey<_ArtworkFlightOverlayState>();
    final entry = OverlayEntry(
      builder: (_) => _ArtworkFlightOverlay(
        key: _flightKey,
        rect: rect,
        path: _artworkPath,
      ),
    );
    _flightEntry = entry;
    Overlay.of(context, rootOverlay: true).insert(entry);
  }

  void _removeFlightEntry() {
    _flightEntry?.remove();
    _flightEntry?.dispose();
    _flightEntry = null;
    _sourceRect = null;
    _artworkFlightActive.value = false;
  }

  Future<void> _restoreArtwork() async {
    final original = _sourceRect;
    if (original != null) {
      await _flightKey.currentState?.animateTo(
        original,
        const Duration(milliseconds: 170),
      );
    }
    _removeFlightEntry();
    if (mounted) {
      setState(() {
        _fingerDown = false;
        _horizontalOffset = 0;
        _verticalOffset = 0;
      });
    }
  }

  Future<void> _finishArtworkFlight(_PlayerRoute route) async {
    final overlayBox = _rootOverlayBox();
    final currentRect = _flightKey.currentState?.currentRect;
    if (overlayBox == null || currentRect == null) {
      _removeFlightEntry();
      return;
    }

    // Keep the moving artwork above the page as it rises from the bottom.
    _installFlightEntry(currentRect);
    await WidgetsBinding.instance.endOfFrame;
    final target = route.artworkRect(overlayBox);
    if (target != null) {
      await _flightKey.currentState?.animateTo(
        target,
        route.transitionDuration,
      );
    } else {
      await Future<void>.delayed(route.transitionDuration);
    }
    _removeFlightEntry();
  }

  void _updateVerticalDrag(DragUpdateDetails details) => setState(() {
    _verticalOffset = (_verticalOffset + details.delta.dy).clamp(-220.0, 28.0);
    _flightKey.currentState?.followDrag(_verticalOffset);
  });

  void _finishVerticalDrag(DragEndDetails details) {
    final expand =
        _verticalOffset < -44 ||
        ((details.primaryVelocity ?? 0) < -500 && _verticalOffset < 0);
    if (!expand || _flightEntry == null) {
      unawaited(_restoreArtwork());
      return;
    }
    if (_opening) return;
    setState(() => _opening = true);
    unawaited(
      _openPlayer(
        context,
        widget.app,
        onPushed: (route) => unawaited(_finishArtworkFlight(route)),
      ).whenComplete(() {
        _opening = false;
        if (mounted) setState(() {});
      }),
    );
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
                onVerticalDragCancel: () => unawaited(_restoreArtwork()),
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
                                                key: _artworkKey,
                                                dimension: 44,
                                                child: ValueListenableBuilder<
                                                  bool
                                                >(
                                                  valueListenable:
                                                      _artworkFlightActive,
                                                  child: Hero(
                                                    tag: _artHero,
                                                    child: Artwork(
                                                      path: artworkPath(
                                                        item.artUri,
                                                      ),
                                                      decodeSize: 176,
                                                    ),
                                                  ),
                                                  builder:
                                                      (
                                                        context,
                                                        inFlight,
                                                        child,
                                                      ) => HeroMode(
                                                        enabled: !inFlight,
                                                        child: Opacity(
                                                          opacity: inFlight
                                                              ? 0
                                                              : 1,
                                                          child: child!,
                                                        ),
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
      );
    },
  );
}

class _Player extends StatefulWidget {
  const _Player({required this.app, required this.artworkKey});
  final AppController app;
  final GlobalKey artworkKey;

  @override
  State<_Player> createState() => _PlayerState();
}

class _ArtworkFlightOverlay extends StatefulWidget {
  const _ArtworkFlightOverlay({
    required this.rect,
    required this.path,
    super.key,
  });

  final Rect rect;
  final String? path;

  @override
  State<_ArtworkFlightOverlay> createState() => _ArtworkFlightOverlayState();
}

class _ArtworkFlightOverlayState extends State<_ArtworkFlightOverlay>
    with SingleTickerProviderStateMixin {
  late Rect _rect = widget.rect;
  late final AnimationController _controller = AnimationController(vsync: this);
  RectTween? _tween;

  Rect get currentRect => _rect;

  void followDrag(double offset) {
    final rise = (-offset).clamp(0.0, 220.0);
    final side = (widget.rect.width * (1 + rise / 160 * 2.35))
        .clamp(widget.rect.width, 240.0)
        .toDouble();
    setState(() {
      _rect = Rect.fromCenter(
        center: Offset(widget.rect.center.dx, widget.rect.center.dy + offset),
        width: side,
        height: side,
      );
    });
  }

  Future<void> animateTo(Rect target, Duration duration) async {
    _controller.stop();
    _controller.duration = duration;
    _tween = RectTween(begin: _rect, end: target);
    _controller.reset();
    await _controller.forward();
    if (mounted) {
      setState(() {
        _rect = target;
        _tween = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) {
      final rect = _tween?.evaluate(_controller) ?? _rect;
      return Positioned.fromRect(
        rect: rect,
        child: IgnorePointer(
          child: Artwork(
            path: widget.path,
            radius: (rect.width * .1).clamp(12, 24).toDouble(),
            decodeSize: 420,
          ),
        ),
      );
    },
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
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
                                        key: widget.artworkKey,
                                        dimension: side,
                                        child: ValueListenableBuilder<bool>(
                                          valueListenable: _artworkFlightActive,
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
                                          builder: (context, inFlight, child) =>
                                              HeroMode(
                                                enabled: !inFlight,
                                                child: Opacity(
                                                  opacity: inFlight ? 0 : 1,
                                                  child: child!,
                                                ),
                                              ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    _LyricsHint(app: app, item: item),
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
    label: context.t('Tap to see the lyrics'),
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
              context.t('Tap to see the lyrics'),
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

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: context.t('More options'),
    icon: const Icon(Icons.more_vert_rounded),
    onSelected: (value) {
      switch (value) {
        case 'queue':
          openQueue(context, app);
        case 'effects':
          openAudioEffects(context, app);
        case 'speed':
          openSpeed(context, app);
        case 'track':
          final currentItem = item;
          if (currentItem == null) return;
          final track =
              app.tracks
                  .where((track) => track.id == currentItem.id)
                  .firstOrNull ??
              app.playback.currentQueue
                  .where((track) => track.id == currentItem.id)
                  .firstOrNull;
          if (track != null) trackMenu(context, app, track);
      }
    },
    itemBuilder: (context) => [
      PopupMenuItem(
        value: 'queue',
        child: _MenuOption(icon: Icons.queue_music_rounded, label: 'Queue'),
      ),
      PopupMenuItem(
        value: 'effects',
        child: _MenuOption(
          icon: Icons.equalizer_rounded,
          label: 'Audio effects',
        ),
      ),
      PopupMenuItem(
        value: 'speed',
        child: _MenuOption(icon: Icons.speed_rounded, label: 'Playback speed'),
      ),
      if (item != null)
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

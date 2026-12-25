import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/track.dart';
import 'components.dart';
import 'library.dart';
import 'tracks.dart';

const _inset = 20.0;
const _recentLimit = 12;
const _cardGap = 12.0;

const _quickTabs = [
  CollectionTab.favorites,
  CollectionTab.added,
  CollectionTab.played,
  CollectionTab.playlists,
  CollectionTab.albums,
  CollectionTab.artists,
];

int _decodeSize(BuildContext context, double width, {required int max}) {
  final pixels = width * MediaQuery.devicePixelRatioOf(context);
  final bucket = (pixels / 32).ceil() * 32;
  return bucket.clamp(64, max).toInt();
}

class HomePage extends StatefulWidget {
  const HomePage({
    required this.app,
    required this.onOpen,
    required this.onImport,
    required this.onPlaylists,
    required this.onSettings,
    super.key,
  });

  final AppController app;
  final ValueChanged<CollectionTab> onOpen;
  final VoidCallback onImport;
  final VoidCallback onPlaylists;
  final VoidCallback onSettings;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  AppController get app => widget.app;

  List<Track> _added = const [];
  List<Track> _most = const [];
  List<Track> _recent = const [];
  List<String> _recentIds = const [];
  Map<String, Track> _byId = const {};
  List<(Track, Object?, Object?)> _snapshot = const [];

  @override
  void initState() {
    super.initState();
    _refreshCollections();
    app.addListener(_onAppChanged);
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.app, app)) {
      oldWidget.app.removeListener(_onAppChanged);
      _refreshCollections();
      app.addListener(_onAppChanged);
    }
  }

  @override
  void dispose() {
    app.removeListener(_onAppChanged);
    super.dispose();
  }

  void _onAppChanged() {
    if (_refreshCollections()) setState(() {});
  }

  bool _refreshCollections() {
    final tracks = app.tracks;
    var catalogChanged = tracks.length != _snapshot.length;
    var countsChanged = false;

    for (var i = 0; !catalogChanged && i < tracks.length; i++) {
      final track = tracks[i];
      final previous = _snapshot[i];

      catalogChanged =
          !identical(previous.$1, track) ||
          previous.$2 != track.importOrder;
      if (previous.$3 != track.playCount) countsChanged = true;
    }

    if (catalogChanged) {
      _byId = {for (final track in tracks) track.id: track};
      _added = List<Track>.of(tracks)
        ..sort((a, b) {
          final order = b.importOrder.compareTo(a.importOrder);
          return order == 0 ? a.id.compareTo(b.id) : order;
        });
    }

    if (catalogChanged || countsChanged) {
      _snapshot = [
        for (final track in tracks) (track, track.importOrder, track.playCount),
      ];
      _most = tracks.where((track) => track.playCount > 0).toList()
        ..sort((a, b) {
          final plays = b.playCount.compareTo(a.playCount);
          if (plays != 0) return plays;
          final order = b.importOrder.compareTo(a.importOrder);
          return order == 0 ? a.id.compareTo(b.id) : order;
        });
    }

    final ids = app.recentIds;
    final recentChanged = catalogChanged || !listEquals(_recentIds, ids);
    if (recentChanged) {
      _recentIds = List<String>.of(ids);
      _recent = _recentIds
          .map((id) => _byId[id])
          .whereType<Track>()
          .toList(growable: false);
    }

    return catalogChanged || countsChanged || recentChanged;
  }

  String _greeting(BuildContext context) {
    final now = DateTime.now();

    return context.t(switch (now.hour) {
      < 4 => 'Late-night listening?',
      4 when now.minute < 30 => 'Late-night listening?',
      < 12 => 'Good morning',
      < 17 => 'Good afternoon',
      < 22 => 'Good evening',
      _ => 'Night owl mode?',
    });
  }

  Widget _heading(BuildContext context, CollectionTab tab) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _inset),
      child: SectionTitle(
        context.t(tab.label),
        action: TextButton(
          onPressed: () => widget.onOpen(tab),
          child: Text(context.t('See all')),
        ),
      ),
    );
  }

  void _openQuickTab(CollectionTab tab) {
    if (tab == CollectionTab.playlists) {
      widget.onPlaylists();
    } else {
      widget.onOpen(tab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = app;
    final recent = _recent;
    final added = _added;
    final most = _most;
    final queue = recent.isNotEmpty ? recent : added;
    final featured = queue.isEmpty ? null : queue.first;

    return ListView(
      key: const PageStorageKey('home-scroll'),
      padding: EdgeInsets.only(bottom: pageBottomInset(context, portrait: 174)),
      children: [
        PageHeader(
          _greeting(context),
          eyebrow: context.t('Auralis'),
          actions: [
            LiquidIcon.filledTonal(
              tooltip: context.t('Settings'),
              onPressed: widget.onSettings,
              icon: const Icon(Icons.settings_outlined),
            ),
            const SizedBox(width: 8),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(_inset, 2, _inset, 14),
          child: _FeaturedCard(
            track: featured,
            onPressed: featured == null
                ? widget.onImport
                : () => attempt(
                    context,
                    () => controller.play(featured, source: queue),
                    error: playbackError,
                  ),
          ),
        ),
        if (recent.isNotEmpty) ...[
          _heading(context, CollectionTab.recent),
          _AnimatedRecentShelf(
            key: ObjectKey(controller),
            app: controller,
            tracks: recent,
          ),
          const SizedBox(height: 12),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _inset),
          child: _QuickAccess(onOpen: _openQuickTab),
        ),
        if (added.isNotEmpty) ...[
          const SizedBox(height: 12),
          _heading(context, CollectionTab.added),
          for (final track in added.take(4))
            Padding(
              key: ValueKey('added:${track.id}'),
              padding: const EdgeInsets.fromLTRB(_inset, 0, _inset, 4),
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => TrackRow(
                  app: controller,
                  track: track,
                  source: added,
                ),
              ),
            ),
        ],
        if (most.isNotEmpty) ...[
          const SizedBox(height: 12),
          _heading(context, CollectionTab.played),
          for (final (index, track) in most.take(3).indexed)
            _RankedTrack(
              key: ValueKey('played:${track.id}'),
              rank: index + 1,
              track: track,
              onTap: () => attempt(
                context,
                () => controller.play(track, source: most),
                error: playbackError,
              ),
            ),
        ],
      ],
    );
  }
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.track, required this.onPressed});

  final Track? track;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final song = track;
    final colors = context.colors;
    const coverSize = 64.0;

    return Glass(
      radius: 28,
      elevation: false,
      accented: true,
      child: Stack(
        children: [
          PositionedDirectional(
            top: -32,
            end: -26,
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: Icon(
                  Icons.album_outlined,
                  size: 190,
                  color: colors.primary.withValues(alpha: .14),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t(
                    song == null ? 'Your music, on your terms.' : 'Local library',
                  ),
                  style: context.type.labelLarge?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (song != null) ...[
                      SizedBox.square(
                        dimension: coverSize,
                        child: Artwork(
                          path: song.artworkPath,
                          radius: 16,
                          decodeSize: _decodeSize(context, coverSize, max: 192),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song?.title ?? context.t('Your library is waiting'),
                            style: context.type.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: song == null ? null : 2,
                            overflow:
                                song == null ? null : TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            song == null
                                ? context.t(
                                    'Discover device music or choose files and '
                                    'folders to build your library.',
                                  )
                                : context.artist(song.artist),
                            style: context.muted,
                            maxLines: song == null ? null : 1,
                            overflow:
                                song == null ? null : TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: LiquidAction.icon(
                    onPressed: onPressed,
                    icon: Icon(
                      song == null ? Icons.radar_rounded : Icons.play_arrow_rounded,
                    ),
                    label: Text(
                      context.t(song == null ? 'Find music' : 'Start listening'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAccess extends StatelessWidget {
  const _QuickAccess({required this.onOpen});

  final ValueChanged<CollectionTab> onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(context.t('Quick access')),
        LayoutBuilder(
          builder: (context, bounds) {
            const gap = 10.0;
            final scale = (MediaQuery.textScalerOf(context).scale(14) / 14)
                .clamp(1.0, 2.0)
                .toDouble();
            final columns = ((bounds.maxWidth + gap) / (140 * scale + gap))
                .floor()
                .clamp(1, 3)
                .toInt();
            final width = (bounds.maxWidth - gap * (columns - 1)) / columns;

            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final tab in _quickTabs)
                  SizedBox(
                    width: width,
                    child: _ShortcutTile(
                      tab: tab,
                      onTap: () => onOpen(tab),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({required this.tab, required this.onTap});

  final CollectionTab tab;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.onSurface.withValues(alpha: .07)),
      ),
      child: LiquidPress(
        radius: 18,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(tab.icon, size: 18, color: colors.primary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.t(tab.label),
                  style: context.type.labelLarge,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnimatedRecentShelf extends StatefulWidget {
  const _AnimatedRecentShelf({
    required this.app,
    required this.tracks,
    super.key,
  });

  final AppController app;
  final List<Track> tracks;

  @override
  State<_AnimatedRecentShelf> createState() => _AnimatedRecentShelfState();
}

class _AnimatedRecentShelfState extends State<_AnimatedRecentShelf> {
  late final Stream<String?> _mediaIds =
      widget.app.playback.mediaItem.map((item) => item?.id).distinct();

  late final Stream<bool> _playing =
      widget.app.playback.player.playingStream.distinct();

  final Set<String> _seenIds = {};

  @override
  void didUpdateWidget(covariant _AnimatedRecentShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.tracks, widget.tracks)) {
      final ids = widget.tracks.take(_recentLimit).map((track) => track.id).toSet();
      _seenIds.retainAll(ids);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);

    return LayoutBuilder(
      builder: (context, bounds) {
        final width = (bounds.maxWidth * .39).clamp(112.0, 175.0).toDouble();
        final textHeight = 1.4 * (scaler.scale(14) + scaler.scale(12));
        final decodeSize = _decodeSize(context, width, max: 384);
        final tracks = widget.tracks;
        final count = tracks.length > _recentLimit ? _recentLimit : tracks.length;

        return SizedBox(
          height: width + textHeight.ceilToDouble() + 20,
          child: StreamBuilder<String?>(
            stream: _mediaIds,
            initialData: app.playback.mediaItem.value?.id,
            builder: (context, media) => StreamBuilder<bool>(
              stream: _playing,
              initialData: app.playback.player.playing,
              builder: (context, playing) {
                final activeId = playing.data == true ? media.data : null;

                return ListView.builder(
                  key: const PageStorageKey<String>('home-recent-scroll'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: _inset),
                  itemCount: count,
                  findChildIndexCallback: (key) {
                    if (key is! ValueKey<String>) return null;

                    for (var i = 0; i < count; i++) {
                      if (tracks[i].id == key.value) return i;
                    }
                    return null;
                  },
                  itemBuilder: (context, index) {
                    final track = tracks[index];

                    return _RecentMotion(
                      key: ValueKey<String>(track.id),
                      index: index,
                      stride: width + _cardGap,
                      direction: direction,
                      reduceMotion: reduceMotion,
                      animateEntry: _seenIds.add(track.id),
                      gapAfter: index + 1 == count ? 0 : _cardGap,
                      child: SizedBox(
                        width: width,
                        child: _RecentTrackCard(
                          app: app,
                          song: track,
                          source: tracks,
                          isPlaying: activeId == track.id,
                          reduceMotion: reduceMotion,
                          decodeSize: decodeSize,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _RecentMotion extends StatefulWidget {
  const _RecentMotion({
    required this.index,
    required this.stride,
    required this.direction,
    required this.reduceMotion,
    required this.animateEntry,
    required this.gapAfter,
    required this.child,
    super.key,
  });

  final int index;
  final double stride;
  final TextDirection direction;
  final bool reduceMotion;
  final bool animateEntry;
  final double gapAfter;
  final Widget child;

  @override
  State<_RecentMotion> createState() => _RecentMotionState();
}

class _RecentMotionState extends State<_RecentMotion>
    with SingleTickerProviderStateMixin {
  AnimationController? _motion;
  double _fromOffset = 0;
  double _fromScale = 1;

  double get _remaining {
    final progress = _motion?.value ?? 1.0;
    return 1.0 - Curves.easeOutCubic.transform(progress);
  }

  void _start(Duration duration) {
    final motion = _motion ??= AnimationController(vsync: this);
    motion.duration = duration;
    motion.forward(from: 0);
  }

  @override
  void initState() {
    super.initState();

    if (widget.animateEntry && !widget.reduceMotion) {
      _fromScale = .96;
      _start(const Duration(milliseconds: 240));
    }
  }

  @override
  void didUpdateWidget(covariant _RecentMotion oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.reduceMotion ||
        oldWidget.direction != widget.direction ||
        oldWidget.stride != widget.stride) {
      _motion?.stop();
      _fromOffset = 0;
      _fromScale = 1;
      return;
    }

    if (oldWidget.index == widget.index) return;

    // Start from the current visual position, even during another move.
    final remaining = _remaining;
    final direction = widget.direction == TextDirection.rtl ? -1.0 : 1.0;
    final delta = (oldWidget.index - widget.index) * widget.stride * direction;

    _fromOffset = delta + _fromOffset * remaining;
    _fromScale = 1 + (_fromScale - 1) * remaining;
    _start(const Duration(milliseconds: 320));
  }

  @override
  void dispose() {
    _motion?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = _motion;
    final child = widget.child;

    return Padding(
      padding: EdgeInsetsDirectional.only(end: widget.gapAfter),
      child: motion == null || widget.reduceMotion
          ? child
          : AnimatedBuilder(
              animation: motion,
              child: child,
              builder: (context, child) {
                final remaining = _remaining;
                final dx = _fromOffset * remaining;
                final scale = 1 + (_fromScale - 1) * remaining;

                Widget result = child!;
                if (scale != 1) {
                  result = Transform.scale(
                    scale: scale,
                    alignment: AlignmentDirectional.topStart,
                    child: result,
                  );
                }
                if (dx != 0) {
                  result = Transform.translate(
                    offset: Offset(dx, 0),
                    child: result,
                  );
                }
                return result;
              },
            ),
    );
  }
}

class _RecentTrackCard extends StatelessWidget {
  const _RecentTrackCard({
    required this.app,
    required this.song,
    required this.source,
    required this.isPlaying,
    required this.reduceMotion,
    required this.decodeSize,
  });

  final AppController app;
  final Track song;
  final List<Track> source;
  final bool isPlaying;
  final bool reduceMotion;
  final int decodeSize;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    void play() {
      attempt(
        context,
        () => app.play(song, source: source),
        error: playbackError,
      );
    }

    void stop() {
      attempt(context, app.playback.stop, error: playbackError);
    }

    return withoutTapFeedback(
      context,
      LiquidPress(
        radius: 17,
        onTap: play,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Artwork(path: song.artworkPath, radius: 17, decodeSize: decodeSize),
                  if (isPlaying)
                    PositionedDirectional(
                      start: 8,
                      bottom: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .72),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(7),
                          child: reduceMotion
                              ? const Icon(
                                  Icons.equalizer_rounded,
                                  size: 15,
                                  color: Colors.white,
                                )
                              : const RepaintBoundary(
                                  child: NowPlayingEqualizer(
                                    height: 15,
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  PositionedDirectional(
                    end: 4,
                    bottom: 4,
                    child: IconButton.filled(
                      tooltip: context.t(isPlaying ? 'Stop' : 'Play'),
                      onPressed: isPlaying ? stop : play,
                      style: IconButton.styleFrom(
                        backgroundColor: isPlaying ? colors.primary : colors.surface,
                        foregroundColor:
                            isPlaying ? colors.onPrimary : colors.primary,
                      ),
                      icon: Icon(
                        isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                        size: 21,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.titleSmall?.copyWith(
                  fontSize: 14,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Flexible(
              child: Text(
                context.artist(song.artist),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.muted?.copyWith(fontSize: 12, height: 1.25),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RankedTrack extends StatelessWidget {
  const _RankedTrack({
    required this.rank,
    required this.track,
    required this.onTap,
    super.key,
  });

  final int rank;
  final Track track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final plays = context.count(
      track.playCount,
      track.playCount == 1 ? 'play' : 'plays',
    );

    return withoutTapFeedback(
      context,
      Card(
        elevation: 0,
        margin: const EdgeInsets.fromLTRB(_inset, 0, _inset, 5),
        child: ListTile(
          onTap: onTap,
          leading: CircleAvatar(
            radius: 17,
            backgroundColor: colors.primary.withValues(alpha: .11),
            foregroundColor: colors.primary,
            child: Text(
              context.digits(rank),
              style: context.type.titleSmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            '${context.artist(track.artist)}  ·  $plays',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.muted,
          ),
        ),
      ),
    );
  }
}

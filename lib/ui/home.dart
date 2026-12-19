import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/track.dart';
import 'components.dart';
import 'library.dart';
import 'tracks.dart';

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
  List<String> _ids = const [];
  Map<String, Track> _byId = const {};
  List<(Track, Object?, Object?)> _snapshot = const [];

  void _refresh() {
    final tracks = app.tracks;
    var changed = tracks.length != _snapshot.length;
    var countsChanged = changed;
    for (var i = 0; !changed && i < tracks.length; i++) {
      final previous = _snapshot[i];
      final track = tracks[i];
      changed = !identical(previous.$1, track) || previous.$2 != track.importOrder;
      if (previous.$3 != track.playCount) countsChanged = true;
    }
    if (changed) {
      _byId = {for (final t in tracks) t.id: t};
      _added = [...tracks]
        ..sort((a, b) => b.importOrder.compareTo(a.importOrder));
    }
    if (changed || countsChanged) {
      _snapshot = [for (final t in tracks) (t, t.importOrder, t.playCount)];
      _most = tracks.where((t) => t.playCount > 0).toList()
        ..sort((a, b) => b.playCount.compareTo(a.playCount));
    }
    final ids = app.recentIds;
    if (changed || !listEquals(_ids, ids)) {
      _ids = List<String>.of(ids);
      _recent = ids.map((id) => _byId[id]).whereType<Track>().toList();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final now = DateTime.now();
    final hour = now.hour;
    final greeting = context.t(switch (hour) {
      < 4 => 'Late-night listening?',
      4 when now.minute < 30 => 'Late-night listening?',
      < 12 => 'Good morning',
      < 17 => 'Good afternoon',
      < 22 => 'Good evening',
      _ => 'Night owl mode?',
    });
    _refresh();
    final recent = _recent;
    final added = _added;
    final most = _most;
    return ListView(
      key: const PageStorageKey('home-scroll'),
      padding: const EdgeInsets.only(bottom: 174),
      children: [
        PageHeader(
          greeting,
          eyebrow: context.t('Auralis'),
          actions: [
            _SettingsAction(onPressed: widget.onSettings),
            const SizedBox(width: 8),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 14),
          child: _lead(
            context,
            recent.isNotEmpty ? recent.first : added.firstOrNull,
            recent.isNotEmpty ? recent : added,
          ),
        ),
        if (recent.isNotEmpty) ...[
          _heading(context, CollectionTab.recent),
          _recentShelf(context, recent),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionTitle(context.t('Quick access')),
              LayoutBuilder(
                builder: (context, bounds) {
                  final minTileWidth = 144.0 * (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0);
                  const gap = 10.0;
                  final columns = ((bounds.maxWidth + gap) / (minTileWidth + gap)).floor().clamp(1, 3).toInt();
                  final width =
                      (bounds.maxWidth - gap * (columns - 1)) / columns;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final item in [
                        CollectionTab.favorites,
                        CollectionTab.added,
                        CollectionTab.played,
                        CollectionTab.playlists,
                        CollectionTab.albums,
                        CollectionTab.artists,
                      ])
                        SizedBox(width: width, child: _shortcut(context, item)),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        if (added.isNotEmpty) ...[
          const SizedBox(height: 8),
          _heading(context, CollectionTab.added),
          for (final song in added.take(4))
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 3),
              child: TrackRow(app: app, track: song, source: added),
            ),
        ],
        if (most.isNotEmpty) ...[
          const SizedBox(height: 8),
          _heading(context, CollectionTab.played),
          for (final (index, track) in most.take(3).indexed)
            withoutTapFeedback(context, Card(
              elevation: 0,
              margin: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: ListTile(
                leading: CircleAvatar(radius: 17, backgroundColor: context.colors.primary.withValues(alpha: .10), child: Text(context.digits(index + 1), style: context.type.titleSmall?.copyWith(color: context.colors.primary, fontWeight: FontWeight.w800))),
                title: Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  context.artist(track.artist),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.muted,
                ),
                trailing: Text(
                  context.count(
                    track.playCount,
                    track.playCount == 1 ? 'play' : 'plays',
                  ),
                ),
                onTap: () => attempt(
                  context,
                  () => app.play(track, source: most),
                  error: playbackError,
                ),
              ),
            )),
        ],
      ],
    );
  }

  Widget _lead(BuildContext context, Track? song, List<Track> source) => Glass(
    radius: 31,
    blur: false,
    elevation: false,
    accented: true,
    child: Stack(
      children: [
        PositionedDirectional(
          top: -42,
          end: -32,
          child: IgnorePointer(
            child: Icon(
              Icons.album_outlined,
              size: 225,
              color: context.colors.primary.withValues(alpha: .17),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(19),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.t(
                  song == null ? 'Your music, on your terms.' : 'Local library',
                ),
                style: context.type.labelLarge?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (song != null) ...[
                    SizedBox.square(
                      dimension: 65,
                      child: Artwork(
                        path: song.artworkPath,
                        radius: 17,
                        decodeSize: 210,
                      ),
                    ),
                    const SizedBox(width: 13),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          song?.title ?? context.t('Your library is waiting'),
                          style: context.type.headlineSmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          song == null
                              ? context.t(
                                  'Discover device music or choose files and folders to build your library.',
                                )
                              : context.artist(song.artist),
                          style: context.muted,
                          maxLines: song == null ? null : 1,
                          overflow: song == null ? null : TextOverflow.ellipsis,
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
                  onPressed: song == null
                      ? widget.onImport
                      : () => attempt(
                          context,
                          () => app.play(song, source: source),
                          error: playbackError,
                        ),
                  icon: Icon(
                    song == null
                        ? Icons.radar_rounded
                        : Icons.play_arrow_rounded,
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

  Widget _heading(BuildContext context, CollectionTab tab) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: SectionTitle(
      context.t(tab.label),
      action: TextButton(
        onPressed: () => widget.onOpen(tab),
        child: Text(context.t('See all')),
      ),
    ),
  );

  Widget _shortcut(BuildContext context, CollectionTab item) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(19),
      border: Border.all(color: context.colors.onSurface.withValues(alpha: .06)),
    ),
    child: LiquidPress(
      radius: 19,
      onTap: item == CollectionTab.playlists ? widget.onPlaylists : () => widget.onOpen(item),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            Container(
              width: 33,
              height: 33,
              decoration: BoxDecoration(
                color: context.colors.primary.withValues(alpha: .11),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(item.icon, size: 18, color: context.colors.primary),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                context.t(item.label),
                style: context.type.labelLarge,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _recentShelf(BuildContext context, List<Track> recent) =>
      _AnimatedRecentShelf(app: app, tracks: recent);
}

class _AnimatedRecentShelf extends StatefulWidget {
  const _AnimatedRecentShelf({
    required this.app,
    required this.tracks,
  });

  final AppController app;
  final List<Track> tracks;

  @override
  State<_AnimatedRecentShelf> createState() => _AnimatedRecentShelfState();
}

class _AnimatedRecentShelfState extends State<_AnimatedRecentShelf> {
  late List<Track> _items = widget.tracks.take(12).toList(growable: false);

  static const _motionDuration = Duration(milliseconds: 360);
  static const _itemGap = 12.0;

  late Stream<String?> _mediaIds = _idsFor(widget.app);

  Stream<String?> _idsFor(AppController app) =>
      app.playback.mediaItem.map((item) => item?.id).distinct();

  @override
  void didUpdateWidget(_AnimatedRecentShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.app, widget.app)) _mediaIds = _idsFor(widget.app);
    if (identical(oldWidget.tracks, widget.tracks)) return;
    // Keep keyed cards alive; each card animates only its paint offset.
    _items = widget.tracks.take(12).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<String?>(
    stream: _mediaIds,
    initialData: widget.app.playback.mediaItem.value?.id,
    builder: (context, mediaSnapshot) => StreamBuilder<bool>(
      stream: widget.app.playback.player.playingStream,
      initialData: widget.app.playback.player.playing,
      builder: (context, playingSnapshot) {
        final currentTrackId = playingSnapshot.data == true
            ? mediaSnapshot.data
            : null;
        final width = (MediaQuery.sizeOf(context).width * .39)
            .clamp(112.0, 175.0)
            .toDouble();
        final height = width +
            64 *
                MediaQuery.textScalerOf(context)
                    .scale(1)
                    .clamp(1.0, 2.0)
                    .toDouble();
        final duration = MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : _motionDuration;
        final contentWidth = _items.isEmpty
            ? 0.0
            : width * _items.length + _itemGap * (_items.length - 1);

        return SizedBox(
          height: height,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SizedBox(
              width: contentWidth,
              height: height,
              child: Stack(
                alignment: AlignmentDirectional.topStart,
                clipBehavior: Clip.none,
                children: [
                  for (final (index, song) in _items.indexed)
                    _RecentShelfEntry(
                      key: ValueKey(song.id),
                      app: widget.app,
                      song: song,
                      source: widget.tracks,
                      isPlaying: currentTrackId == song.id,
                      targetOffset: index * (width + _itemGap),
                      width: width,
                      height: height,
                      rightToLeft:
                          Directionality.of(context) == TextDirection.rtl,
                      motionDuration: duration,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _RecentShelfEntry extends StatefulWidget {
  const _RecentShelfEntry({
    required this.app,
    required this.song,
    required this.source,
    required this.isPlaying,
    required this.targetOffset,
    required this.width,
    required this.height,
    required this.rightToLeft,
    required this.motionDuration,
    super.key,
  });

  final AppController app;
  final Track song;
  final List<Track> source;
  final bool isPlaying;
  final double targetOffset;
  final double width;
  final double height;
  final bool rightToLeft;
  final Duration motionDuration;

  @override
  State<_RecentShelfEntry> createState() => _RecentShelfEntryState();
}

class _RecentShelfEntryState extends State<_RecentShelfEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: widget.motionDuration,
  );
  late Animation<double> _offset = AlwaysStoppedAnimation(
    widget.targetOffset,
  );

  @override
  void didUpdateWidget(_RecentShelfEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.targetOffset == widget.targetOffset) return;

    _motion.stop();
    if (widget.motionDuration == Duration.zero) {
      _offset = AlwaysStoppedAnimation(widget.targetOffset);
      return;
    }

    _motion.duration = widget.motionDuration;
    _offset = Tween<double>(
      begin: _offset.value,
      end: widget.targetOffset,
    ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(_motion);
    _motion.forward(from: 0);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    child: RepaintBoundary(
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: .96, end: 1),
          duration: widget.motionDuration == Duration.zero
              ? Duration.zero
              : const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          builder: (context, scale, child) => Transform.scale(
            scale: scale,
            alignment: AlignmentDirectional.centerStart,
            child: child,
          ),
          child: _RecentTrackCard(
            app: widget.app,
            song: widget.song,
            source: widget.source,
            isPlaying: widget.isPlaying,
          ),
        ),
      ),
    ),
    builder: (context, child) => Transform.translate(
      offset: Offset(
        widget.rightToLeft ? -_offset.value : _offset.value,
        0,
      ),
      child: child,
    ),
  );
}

class _RecentTrackCard extends StatelessWidget {
  const _RecentTrackCard({
    required this.app,
    required this.song,
    required this.source,
    required this.isPlaying,
  });

  final AppController app;
  final Track song;
  final List<Track> source;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    final actionStyle = IconButton.styleFrom(
      backgroundColor: context.colors.surface,
      foregroundColor: context.colors.primary,
      overlayColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      shape: const CircleBorder(),
    );
    return withoutTapFeedback(context, LiquidPress(
      radius: 16,
      onTap: () => attempt(
        context,
        () => app.play(song, source: source),
        error: playbackError,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Artwork(
                  path: song.artworkPath,
                  radius: 18,
                  decodeSize: ((MediaQuery.sizeOf(context).width * .39)
                              .clamp(112.0, 175.0) *
                          MediaQuery.devicePixelRatioOf(context))
                      .ceil().clamp(128, 420).toInt(),
                ),
                if (isPlaying)
                  PositionedDirectional(
                    bottom: 8,
                    start: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .62),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(6),
                        child: NowPlayingEqualizer(
                          height: 15,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                PositionedDirectional(
                  bottom: 8,
                  end: 8,
                  child: isPlaying
                      ? IconButton(
                          tooltip: context.t('Stop'),
                          onPressed: () => attempt(
                            context,
                            app.playback.stop,
                            error: playbackError,
                          ),
                          constraints: const BoxConstraints.tightFor(
                            width: 40,
                            height: 40,
                          ),
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          style: actionStyle,
                          icon: const Icon(Icons.stop_rounded, size: 20),
                        )
                      : IconButton(
                          tooltip: context.t('Play'),
                          onPressed: () => attempt(
                            context,
                            () => app.play(song, source: source),
                            error: playbackError,
                          ),
                          constraints: const BoxConstraints.tightFor(
                            width: 40,
                            height: 40,
                          ),
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          style: actionStyle,
                          icon: const Icon(
                            Icons.play_arrow_rounded,
                            size: 20,
                          ),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          Flexible(
            child: Text(
              song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.type.titleMedium,
            ),
          ),
          Flexible(
            child: Text(
              context.artist(song.artist),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.muted,
            ),
          ),
        ],
      ),
    ));
  }
}

class _SettingsAction extends StatelessWidget {
  const _SettingsAction({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => LiquidIcon.filledTonal(
    tooltip: context.t('Settings'),
    onPressed: onPressed,
    icon: const Icon(Icons.settings_outlined),
  );
}

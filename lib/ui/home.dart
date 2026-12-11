import 'package:audio_service/audio_service.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/track.dart';
import 'components.dart';
import 'library.dart';
import 'tracks.dart';

class HomePage extends StatelessWidget {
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
    final byId = {for (final track in app.tracks) track.id: track};
    final recent = app.recentIds
        .map((id) => byId[id])
        .whereType<Track>()
        .toList();
    final added = [...app.tracks]
      ..sort((a, b) => b.importOrder.compareTo(a.importOrder));
    final most = app.tracks.where((track) => track.playCount > 0).toList()
      ..sort((a, b) => b.playCount.compareTo(a.playCount));
    return ListView(
      key: const PageStorageKey('home-scroll'),
      padding: const EdgeInsets.only(bottom: 174),
      children: [
        PageHeader(
          greeting,
          eyebrow: context.t('Auralis'),
          actions: [
            _SettingsAction(onPressed: onSettings),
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
                  final columns =
                      MediaQuery.textScalerOf(context).scale(14) > 21 ? 1 : 2;
                  const gap = 8.0;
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
            Card(
              margin: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: ListTile(
                leading: Text(
                  context.digits(index + 1),
                  style: context.type.titleLarge?.copyWith(
                    color: context.colors.primary,
                  ),
                ),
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
            ),
        ],
      ],
    );
  }

  Widget _lead(BuildContext context, Track? song, List<Track> source) => Glass(
    radius: 31,
    blur: false,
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
                      ? onImport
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
        onPressed: () => onOpen(tab),
        child: Text(context.t('See all')),
      ),
    ),
  );

  Widget _shortcut(BuildContext context, CollectionTab item) => Glass(
    blur: false,
    elevation: false,
    radius: 19,
    child: LiquidPress(
      radius: 19,
      onTap: item == CollectionTab.playlists ? onPlaylists : () => onOpen(item),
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

  Widget _recentShelf(BuildContext context, List<Track> recent) {
    final width = (MediaQuery.sizeOf(context).width * .39)
        .clamp(112.0, 175.0)
        .toDouble();
    return StreamBuilder(
      stream: app.playback.mediaItem,
      initialData: app.playback.mediaItem.value,
      builder: (context, mediaSnapshot) => StreamBuilder(
        stream: app.playback.player.playingStream,
        initialData: app.playback.player.playing,
        builder: (context, playbackSnapshot) {
          final currentTrackId = playbackSnapshot.data == true
              ? mediaSnapshot.data?.id
              : null;
          final actionStyle = IconButton.styleFrom(
            backgroundColor: context.colors.surface,
            foregroundColor: context.colors.primary,
            overlayColor: Colors.transparent,
            splashFactory: NoSplash.splashFactory,
            shape: const CircleBorder(),
          );
          return SizedBox(
            height:
                width +
                64 *
                    MediaQuery.textScalerOf(context)
                        .scale(1)
                        .clamp(1.0, 2.0)
                        .toDouble(),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              itemCount: recent.take(12).length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final song = recent[index];
                final isPlaying = currentTrackId == song.id;
                return SizedBox(
                  width: width,
                  child: LiquidPress(
                    radius: 16,
                    onTap: () => attempt(
                      context,
                      () => app.play(song, source: recent),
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
                                decodeSize: 420,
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
                                    child: Padding(
                                      padding: const EdgeInsets.all(6),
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
                                        constraints:
                                            const BoxConstraints.tightFor(
                                              width: 40,
                                              height: 40,
                                            ),
                                        padding: EdgeInsets.zero,
                                        visualDensity: VisualDensity.compact,
                                        style: actionStyle,
                                        icon: const Icon(
                                          Icons.stop_rounded,
                                          size: 20,
                                        ),
                                      )
                                    : IconButton(
                                        tooltip: context.t('Play'),
                                        onPressed: () => attempt(
                                          context,
                                          () => app.play(song, source: recent),
                                          error: playbackError,
                                        ),
                                        constraints:
                                            const BoxConstraints.tightFor(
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
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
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
  final _listKey = GlobalKey<AnimatedListState>();
  late List<Track> _items = widget.tracks.take(12).toList();
  bool _syncScheduled = false;

  static const _motionDuration = Duration(milliseconds: 300);

  @override
  void didUpdateWidget(_AnimatedRecentShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.tracks.take(12).toList();
    final sameOrder = _items.length == next.length &&
        List.generate(_items.length, (index) => index).every(
          (index) => _items[index].id == next[index].id,
        );
    if (sameOrder) {
      _items = next;
    } else {
      _scheduleSync();
    }
  }

  void _scheduleSync() {
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (!mounted) return;

      final next = widget.tracks.take(12).toList();
      final targetIds = next.map((track) => track.id).toSet();
      final list = _listKey.currentState;
      if (list == null) {
        setState(() => _items = next);
        return;
      }

      for (var index = _items.length - 1; index >= 0; index--) {
        if (targetIds.contains(_items[index].id)) continue;
        final removed = _items.removeAt(index);
        list.removeItem(
          index,
          (context, animation) => _animatedCard(
            context,
            removed,
            animation,
            isPlaying: false,
            removing: true,
          ),
          duration: _motionDuration,
        );
      }

      for (var index = 0; index < next.length; index++) {
        if (index < _items.length && _items[index].id == next[index].id) {
          _items[index] = next[index];
          continue;
        }

        final existingIndex = _items.indexWhere(
          (track) => track.id == next[index].id,
        );
        if (existingIndex >= 0) {
          final moved = _items.removeAt(existingIndex);
          list.removeItem(
            existingIndex,
            (context, animation) => _animatedCard(
              context,
              moved,
              animation,
              isPlaying: false,
              removing: true,
            ),
            duration: _motionDuration,
          );
        }

        _items.insert(index, next[index]);
        list.insertItem(index, duration: _motionDuration);
      }

      if (_items.length > next.length) {
        for (var index = _items.length - 1; index >= next.length; index--) {
          final removed = _items.removeAt(index);
          list.removeItem(
            index,
            (context, animation) => _animatedCard(
              context,
              removed,
              animation,
              isPlaying: false,
              removing: true,
            ),
            duration: _motionDuration,
          );
        }
      }
      setState(() {});
    });
  }

  Widget _animatedCard(
    BuildContext context,
    Track song,
    Animation<double> animation, {
    required bool isPlaying,
    bool removing = false,
  }) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final travel = rtl ? 0.24 : -0.24;
    final slide = Tween<Offset>(
      begin: removing ? Offset.zero : Offset(travel, 0),
      end: removing ? Offset(travel, 0) : Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      ),
    );
    final width = (MediaQuery.sizeOf(context).width * .39)
        .clamp(112.0, 175.0)
        .toDouble();
    final height = width +
        64 *
            MediaQuery.textScalerOf(context)
                .scale(1)
                .clamp(1.0, 2.0)
                .toDouble();
    return SizeTransition(
      axis: Axis.horizontal,
      axisAlignment: rtl ? 1 : -1,
      sizeFactor: animation,
      child: FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: slide,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: SizedBox(
              width: width,
              height: height,
              child: _RecentTrackCard(
                app: widget.app,
                song: song,
                source: widget.tracks,
                isPlaying: isPlaying,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<MediaItem?>(
    stream: widget.app.playback.mediaItem,
    initialData: widget.app.playback.mediaItem.value,
    builder: (context, mediaSnapshot) => StreamBuilder<bool>(
      stream: widget.app.playback.player.playingStream,
      initialData: widget.app.playback.player.playing,
      builder: (context, playingSnapshot) {
        final currentTrackId = playingSnapshot.data == true
            ? mediaSnapshot.data?.id
            : null;
        return SizedBox(
          height:
              (MediaQuery.sizeOf(context).width * .39)
                  .clamp(112.0, 175.0)
                  .toDouble() +
              64 *
                  MediaQuery.textScalerOf(context)
                      .scale(1)
                      .clamp(1.0, 2.0)
                      .toDouble(),
          child: AnimatedList(
            key: _listKey,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            initialItemCount: _items.length,
            itemBuilder: (context, index, animation) {
              final song = _items[index];
              return _animatedCard(
                context,
                song,
                animation,
                isPlaying: currentTrackId == song.id,
              );
            },
          ),
        );
      },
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
    return LiquidPress(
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
                  decodeSize: 420,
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
    );
  }
}

class _SettingsAction extends StatefulWidget {
  const _SettingsAction({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_SettingsAction> createState() => _SettingsActionState();
}

class _SettingsActionState extends State<_SettingsAction> {
  double _turns = 0;

  void _activate() {
    setState(() => _turns = (_turns + .14) % 1);
    widget.onPressed();
  }

  @override
  Widget build(BuildContext context) => LiquidIcon.filledTonal(
    tooltip: context.t('Settings'),
    onPressed: _activate,
    icon: AnimatedRotation(
      turns: _turns,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      child: const Icon(Icons.settings_outlined),
    ),
  );
}

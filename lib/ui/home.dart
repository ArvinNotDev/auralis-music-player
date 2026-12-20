import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/track.dart';
import 'components.dart';
import 'library.dart';
import 'tracks.dart';

const _pageInset = 20.0;
const _recentLimit = 12;

const _quickTabs = [
  CollectionTab.favorites,
  CollectionTab.added,
  CollectionTab.played,
  CollectionTab.playlists,
  CollectionTab.albums,
  CollectionTab.artists,
];

int _artworkSize(
  BuildContext context,
  double logicalSize, {
  required int limit,
}) {
  final pixels = logicalSize * MediaQuery.devicePixelRatioOf(context);
  // Group nearby sizes so small layout changes can reuse decoded artwork.
  final bucket = (pixels / 32).ceil() * 32;
  return bucket.clamp(64, limit).toInt();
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
  List<Track> _mostPlayed = const [];
  List<Track> _recent = const [];
  List<String> _recentIds = const [];
  Map<String, Track> _tracksById = const {};
  List<(Track, Object?, int)> _snapshot = const [];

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
    if (_refreshCollections()) {
      setState(() {});
    }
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
      if (previous.$3 != track.playCount) {
        countsChanged = true;
      }
    }

    if (catalogChanged) {
      _tracksById = {for (final track in tracks) track.id: track};
      _added = List<Track>.of(tracks)
        ..sort((a, b) {
          final order = b.importOrder.compareTo(a.importOrder);
          return order != 0 ? order : a.id.compareTo(b.id);
        });
    }

    if (catalogChanged || countsChanged) {
      _snapshot = [
        for (final track in tracks) (track, track.importOrder, track.playCount),
      ];
      _mostPlayed = tracks.where((track) => track.playCount > 0).toList()
        ..sort((a, b) {
          final count = b.playCount.compareTo(a.playCount);
          if (count != 0) return count;
          final order = b.importOrder.compareTo(a.importOrder);
          return order != 0 ? order : a.id.compareTo(b.id);
        });
    }

    final ids = app.recentIds;
    final recentChanged = catalogChanged || !listEquals(_recentIds, ids);

    if (recentChanged) {
      _recentIds = List<String>.of(ids);
      _recent = _recentIds
          .map((id) => _tracksById[id])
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
      padding: const EdgeInsets.symmetric(horizontal: _pageInset),
      child: SectionTitle(
        context.t(tab.label),
        action: TextButton(
          onPressed: () => widget.onOpen(tab),
          child: Text(context.t('See all')),
        ),
      ),
    );
  }

  void _openShortcut(CollectionTab tab) {
    if (tab == CollectionTab.playlists) {
      widget.onPlaylists();
    } else {
      widget.onOpen(tab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final added = _added;
    final mostPlayed = _mostPlayed;
    final recent = _recent;
    final featuredQueue = recent.isNotEmpty ? recent : added;
    final featured = featuredQueue.isEmpty ? null : featuredQueue.first;

    return ListView(
      key: const PageStorageKey<String>('home-scroll'),
      padding: const EdgeInsets.only(bottom: 174),
      children: [
        PageHeader(
          _greeting(context),
          eyebrow: context.t('Auralis'),
          actions: [
            IconButton.filledTonal(
              tooltip: context.t('Settings'),
              onPressed: widget.onSettings,
              icon: const Icon(Icons.settings_outlined),
            ),
            const SizedBox(width: 8),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(_pageInset, 2, _pageInset, 20),
          child: _FeaturedCard(
            track: featured,
            onPressed: featured == null
                ? widget.onImport
                : () => attempt(
                    context,
                    () => app.play(featured, source: featuredQueue),
                    error: playbackError,
                  ),
          ),
        ),
        if (recent.isNotEmpty) ...[
          _heading(context, CollectionTab.recent),
          _RecentShelf(
            key: ObjectKey(app),
            app: app,
            tracks: recent,
          ),
          const SizedBox(height: 16),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _pageInset),
          child: _QuickAccess(onOpen: _openShortcut),
        ),
        if (added.isNotEmpty) ...[
          const SizedBox(height: 16),
          _heading(context, CollectionTab.added),
          for (final track in added.take(4))
            Padding(
              key: ValueKey<String>('added:${track.id}'),
              padding: const EdgeInsets.fromLTRB(_pageInset, 0, _pageInset, 4),
              // Keep row-specific state such as favorites up to date without
              // rebuilding the header, shortcuts or featured card.
              child: ListenableBuilder(
                listenable: app,
                builder: (context, _) => TrackRow(
                  app: app,
                  track: track,
                  source: added,
                ),
              ),
            ),
        ],
        if (mostPlayed.isNotEmpty) ...[
          const SizedBox(height: 12),
          _heading(context, CollectionTab.played),
          for (final (index, track) in mostPlayed.take(3).indexed)
            _RankedTrack(
              key: ValueKey<String>('played:${track.id}'),
              rank: index + 1,
              track: track,
              onTap: () => attempt(
                context,
                () => app.play(track, source: mostPlayed),
                error: playbackError,
              ),
            ),
        ],
      ],
    );
  }
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({
    required this.track,
    required this.onPressed,
  });

  final Track? track;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final song = track;
    final colors = context.colors;
    const coverSize = 64.0;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            Color.alphaBlend(
              colors.primary.withValues(alpha: .13),
              colors.surfaceContainerLow,
            ),
            colors.surfaceContainerLow,
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                      radius: 14,
                      decodeSize: _artworkSize(context, coverSize, limit: 192),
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
                        maxLines: song == null ? null : 2,
                        overflow: song == null ? null : TextOverflow.ellipsis,
                        style: context.type.titleLarge?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        song == null
                            ? context.t(
                                'Discover device music or choose files and '
                                'folders to build your library.',
                              )
                            : context.artist(song.artist),
                        maxLines: song == null ? null : 1,
                        overflow: song == null ? null : TextOverflow.ellipsis,
                        style: context.muted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onPressed,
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
          builder: (context, constraints) {
            const gap = 10.0;
            final scale = (MediaQuery.textScalerOf(context).scale(14) / 14)
                .clamp(1.0, 2.0)
                .toDouble();
            final minWidth = 140 * scale;
            final columns = ((constraints.maxWidth + gap) / (minWidth + gap))
                .floor()
                .clamp(1, 3)
                .toInt();
            final width = (constraints.maxWidth - (columns - 1) * gap) / columns;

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
  const _ShortcutTile({
    required this.tab,
    required this.onTap,
  });

  final CollectionTab tab;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const radius = BorderRadius.all(Radius.circular(16));

    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  tab.icon,
                  size: 18,
                  color: colors.onSecondaryContainer,
                ),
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

class _RecentShelf extends StatefulWidget {
  const _RecentShelf({
    required this.app,
    required this.tracks,
    super.key,
  });

  final AppController app;
  final List<Track> tracks;

  @override
  State<_RecentShelf> createState() => _RecentShelfState();
}

class _RecentShelfState extends State<_RecentShelf> {
  late final Stream<String?> _mediaIds =
      widget.app.playback.mediaItem.map((item) => item?.id).distinct();

  late final Stream<bool> _playing =
      widget.app.playback.player.playingStream.distinct();

  @override
  Widget build(BuildContext context) {
    final app = widget.app;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth * .39)
            .clamp(112.0, 168.0)
            .toDouble();
        final scaler = MediaQuery.textScalerOf(context);
        final textHeight = 1.35 * (scaler.scale(14) + scaler.scale(12));
        final decodeSize = _artworkSize(context, width, limit: 384);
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
                  padding: const EdgeInsets.symmetric(horizontal: _pageInset),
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

                    return Padding(
                      key: ValueKey<String>(track.id),
                      padding: EdgeInsetsDirectional.only(
                        end: index + 1 == count ? 0 : 12,
                      ),
                      child: SizedBox(
                        width: width,
                        child: _RecentCard(
                          app: app,
                          track: track,
                          source: tracks,
                          isPlaying: activeId == track.id,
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

class _RecentCard extends StatelessWidget {
  const _RecentCard({
    required this.app,
    required this.track,
    required this.source,
    required this.isPlaying,
    required this.decodeSize,
  });

  final AppController app;
  final Track track;
  final List<Track> source;
  final bool isPlaying;
  final int decodeSize;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    void play() {
      attempt(context, () => app.play(track, source: source), error: playbackError);
    }

    void stop() {
      attempt(context, app.playback.stop, error: playbackError);
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: play,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Artwork(
                    path: track.artworkPath,
                    radius: 16,
                    decodeSize: decodeSize,
                  ),
                  if (isPlaying)
                    PositionedDirectional(
                      start: 8,
                      bottom: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(7),
                          child: Icon(
                            Icons.equalizer_rounded,
                            color: colors.onPrimaryContainer,
                            size: 16,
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
                        backgroundColor: isPlaying
                            ? colors.primary
                            : colors.surface,
                        foregroundColor: isPlaying
                            ? colors.onPrimary
                            : colors.onSurface,
                      ),
                      icon: Icon(
                        isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.type.titleSmall?.copyWith(
                fontSize: 14,
                height: 1.25,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              context.artist(track.artist),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.type.bodySmall?.copyWith(
                fontSize: 12,
                height: 1.25,
                color: colors.onSurfaceVariant,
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

    return Card(
      elevation: 0,
      color: colors.surfaceContainerLow,
      margin: const EdgeInsets.fromLTRB(_pageInset, 0, _pageInset, 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        onTap: onTap,
        leading: CircleAvatar(
          radius: 17,
          backgroundColor: colors.secondaryContainer,
          foregroundColor: colors.onSecondaryContainer,
          child: Text(context.digits(rank), maxLines: 1),
        ),
        title: Text(
          track.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${context.artist(track.artist)}  ·  '
          '${context.count(track.playCount, track.playCount == 1 ? 'play' : 'plays')}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.muted,
        ),
      ),
    );
  }
}

// ignore: deprecated_member_use
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/track.dart';
import 'components.dart';
import 'playlists.dart';
import 'tracks.dart';
import 'play_statistics.dart';

const MethodChannel _trackActions = MethodChannel(
  'dev.auralis.auralis/track_actions',
);

enum CollectionTab {
  songs('Songs', Icons.music_note_rounded),
  albums('Albums', Icons.album_rounded),
  artists('Artists', Icons.person_outline_rounded),
  albumArtists('Album artists', Icons.people_outline_rounded),
  genres('Genres', Icons.category_outlined),
  folders('Folders', Icons.folder_outlined),
  playlists('Playlists', Icons.queue_music_rounded),
  favorites('Favorites', Icons.favorite_border_rounded),
  added('Recently added', Icons.history_rounded),
  played('Most played', Icons.bar_chart_rounded),
  recent('Recently played', Icons.history_rounded);

  const CollectionTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum _Sort {
  title('Title', Icons.sort_by_alpha_rounded),
  artist('Artist', Icons.person_outline_rounded),
  album('Album', Icons.album_outlined),
  date('Recently added', Icons.add_circle_outline_rounded),
  duration('Duration', Icons.timer_outlined),
  recent('Recently played', Icons.history_rounded);

  const _Sort(this.label, this.icon);
  final String label;
  final IconData icon;
}

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    required this.app,
    required this.tab,
    required this.onTab,
    required this.onImport,
    required this.onSearch,
    super.key,
  });
  final AppController app;
  final CollectionTab tab;
  final ValueChanged<CollectionTab> onTab;
  final VoidCallback onImport;
  final VoidCallback onSearch;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  _Sort _sort = _Sort.date;
  final GlobalKey _headerKey = GlobalKey();
  double _headerHeight = 154;
  final Set<String> _selectedTrackIds = <String>{};
  List<Track>? _songsCache;
  List<Track>? _songsCacheTracks;
  List<Track>? _songsCacheFavorites;
  List<String>? _songsCacheRecentIds;
  CollectionTab? _songsCacheTab;
  _Sort? _songsCacheSort;
  List<MusicGroup>? _groupsCache;
  List<Track>? _groupsCacheTracks;
  CollectionTab? _groupsCacheTab;
  late final _currentTrackIdStream = app.playback.mediaItem
      .map((item) => item?.id)
      .distinct();
  late final _playingStream = app.playback.player.playingStream;
  static const int _songPageSize = 150;
  int _visibleSongCount = _songPageSize;
  CollectionTab? _visibleSongsTab;
  _Sort? _visibleSongsSort;
  AppController get app => widget.app;
  bool get _selectionMode => _selectedTrackIds.isNotEmpty;
  List<Track> get _selectedTracks => _songs()
      .where((track) => _selectedTrackIds.contains(track.id))
      .toList(growable: false);
  CollectionTab get tab => widget.tab;
  bool get _landscape => isLandscapePhoneLayout(context);
  double get _headerTop =>
      MediaQuery.paddingOf(context).top + (_landscape ? 10 : 5);
  double get _contentTop => _headerTop + _headerHeight + (_landscape ? 5 : 8);

  @override
  void initState() {
    super.initState();
    _measureHeader();
  }

  @override
  void didUpdateWidget(covariant LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab) _selectedTrackIds.clear();
  }

  void _startSelection(Track track) {
    if (_selectedTrackIds.add(track.id)) setState(() {});
  }

  void _toggleSelection(Track track) {
    setState(() {
      if (!_selectedTrackIds.add(track.id)) {
        _selectedTrackIds.remove(track.id);
      }
    });
  }

  void _clearSelection() {
    if (_selectedTrackIds.isEmpty) return;
    setState(_selectedTrackIds.clear);
  }

  void _toggleSelectAll() {
    final visibleIds = _songs().map((track) => track.id).toSet();
    if (visibleIds.isEmpty) return;
    setState(() {
      if (_selectedTrackIds.containsAll(visibleIds)) {
        _selectedTrackIds.removeAll(visibleIds);
      } else {
        _selectedTrackIds.addAll(visibleIds);
      }
    });
  }

  bool get _allVisibleSelected {
    final songs = _songs();
    return songs.isNotEmpty &&
        songs.every((track) => _selectedTrackIds.contains(track.id));
  }

  Widget _selectionAction(
    BuildContext context,
    String label,
    IconData icon,
    bool enabled,
    VoidCallback onPressed,
  ) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 7),
    child: ActionChip(
      avatar: Icon(icon, size: 18),
      label: Text(context.t(label)),
      onPressed: enabled ? onPressed : null,
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: context.colors.outlineVariant),
      shape: const StadiumBorder(),
    ),
  );

  Widget _buildSelectionActions(BuildContext context) {
    final selected = _selectedTracks;
    final available = selected.where((track) => track.available).toList();
    final allFavorite = available.isNotEmpty &&
        available.every((track) => track.favorite);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 10),
      child: Row(
        children: [
          _selectionAction(
            context,
            'Play selected',
            Icons.play_arrow_rounded,
            available.isNotEmpty,
            _playSelected,
          ),
          _selectionAction(
            context,
            'Add to queue',
            Icons.queue_music_rounded,
            available.isNotEmpty,
            _queueSelected,
          ),
          _selectionAction(
            context,
            'Add to playlist',
            Icons.playlist_add_rounded,
            available.isNotEmpty,
            _addSelectedToPlaylist,
          ),
          _selectionAction(
            context,
            allFavorite
                ? 'Remove selected tracks from favorites'
                : 'Add selected tracks to favorites',
            allFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            available.isNotEmpty,
            _toggleSelectedFavorite,
          ),
          _selectionAction(
            context,
            'Share selected tracks',
            Icons.share_rounded,
            available.isNotEmpty,
            _shareSelected,
          ),
          _selectionAction(
            context,
            'Delete',
            Icons.delete_outline_rounded,
            selected.isNotEmpty,
            _deleteSelected,
          ),
        ],
      ),
    );
  }

  Future<void> _playSelected() async {
    final selected = _selectedTracks.where((track) => track.available).toList();
    if (selected.isEmpty) return;
    await attempt(
      context,
      () async {
        await app.playAll(selected);
        if (mounted) _clearSelection();
      },
      error: playbackError,
    );
  }

  Future<void> _queueSelected() async {
    final selected = _selectedTracks.where((track) => track.available).toList();
    if (selected.isEmpty) return;
    await attempt(
      context,
      () async {
        for (final track in selected) {
          await app.playback.addQueueItem(app.mediaItem(track));
        }
        if (mounted) feedback(context, context.t('Added selected tracks to queue'));
      },
      error: playbackError,
    );
  }

  Future<void> _addSelectedToPlaylist() async {
    final selected = _selectedTracks.where((track) => track.available).toList();
    if (selected.isEmpty) return;
    final id = await options(context, context.t('Add to playlist'), [
      (
        value: '',
        label: context.t('New playlist'),
        icon: Icons.add_rounded,
        selected: false,
      ),
      for (final playlist in app.playlists)
        (
          value: playlist['id']! as String,
          label: playlist['name']! as String,
          icon: Icons.queue_music_rounded,
          selected: false,
        ),
    ]);
    if (!mounted || id == null) return;
    String? playlistId = id;
    if (id.isEmpty) {
      final name = await playlistName(context);
      if (!mounted || name == null) return;
      playlistId = await app.createPlaylist(name);
    }
    final selectedPlaylistId = playlistId;
    if (selectedPlaylistId == null || selectedPlaylistId.isEmpty || !mounted) {
      return;
    }
    await attempt(context, () async {
      await app.addTracksToPlaylist(selectedPlaylistId, selected);
      if (mounted) feedback(context, context.t('Added selected tracks to playlist'));
    });
  }

  Future<void> _toggleSelectedFavorite() async {
    final selected = _selectedTracks
        .where((track) => track.available)
        .toList(growable: false);
    if (selected.isEmpty) return;
    final shouldFavorite = !selected.every((track) => track.favorite);
    await attempt(context, () async {
      await app.setTracksFavorite(selected, shouldFavorite);
      if (mounted) {
        if (!shouldFavorite && tab == CollectionTab.favorites) {
          _clearSelection();
        }
        feedback(
          context,
          context.t(
            shouldFavorite
                ? 'Added selected tracks to favorites'
                : 'Removed selected tracks from favorites',
          ),
        );
      }
    });
  }

  Future<void> _shareSelected() async {
    final selected = _selectedTracks.where((track) => track.available).toList();
    if (selected.isEmpty) return;
    try {
      await _trackActions.invokeMethod<bool>('shareTracks', {
        'tracks': [
          for (final track in selected)
            {
              'location': track.playbackLocation,
              'displayName': track.fileName ?? track.title,
            },
        ],
      });
    } on PlatformException catch (error) {
      if (mounted) {
        feedback(
          context,
          error.message ?? context.t('Could not share the selected tracks.'),
        );
      }
    } on MissingPluginException {
      if (mounted) {
        feedback(context, context.t('This action is not available on this device.'));
      }
    } catch (error) {
      if (mounted) {
        feedback(context, context.t('Could not share the selected tracks.'));
      }
    }
  }

  Future<void> _resumeSelectedTrack(String? trackId, bool wasPlaying) async {
    if (!wasPlaying ||
        trackId == null ||
        app.playback.mediaItem.value?.id != trackId ||
        app.playback.player.playing) {
      return;
    }
    await app.playback.play();
  }

  Future<void> _deleteSelected() async {
    final selected = _selectedTracks;
    if (selected.isEmpty) return;
    final accepted = await confirm(
      context,
      context.t('Delete selected tracks?'),
      context.t(
        'The selected audio files will be permanently deleted from this device and removed from your Auralis library and playlists.',
      ),
      context.t('Delete'),
    );
    if (!mounted || !accepted) return;

    final available = selected.where((track) => track.available).toList();
    final currentTrackId = app.playback.mediaItem.value?.id;
    final wasPlaying = currentTrackId != null &&
        selected.any((track) => track.id == currentTrackId) &&
        app.playback.player.playing;

    try {
      if (wasPlaying) await app.playback.pause();
      final deletedIds = available.isEmpty
          ? <String>{}
          : (await _trackActions.invokeMethod<List<dynamic>>('deleteTracks', {
                  'tracks': [
                    for (final track in available)
                      {
                        'id': track.id,
                        'location': track.playbackLocation,
                      },
                  ],
                }) ??
                const <dynamic>[])
              .whereType<String>()
              .toSet();
      final removed = selected
          .where((track) => !track.available || deletedIds.contains(track.id))
          .toList(growable: false);
      if (removed.isEmpty) {
        await _resumeSelectedTrack(currentTrackId, wasPlaying);
        return;
      }
      final removedIds = removed.map((track) => track.id).toSet();
      await app.deleteTracks(removed);
      if (!removedIds.contains(currentTrackId)) {
        await _resumeSelectedTrack(currentTrackId, wasPlaying);
      }
      if (mounted) {
        setState(() => _selectedTrackIds.removeAll(removedIds));
        feedback(context, context.t('Tracks deleted'));
      }
    } on PlatformException catch (error) {
      await _resumeSelectedTrack(currentTrackId, wasPlaying);
      if (mounted) {
        feedback(
          context,
          error.message ?? context.t('The action could not be completed.'),
        );
      }
    } on MissingPluginException {
      await _resumeSelectedTrack(currentTrackId, wasPlaying);
      if (mounted) {
        feedback(context, context.t('This action is not available on this device.'));
      }
    } catch (error) {
      await _resumeSelectedTrack(currentTrackId, wasPlaying);
      if (mounted) {
        feedback(context, context.t('The action could not be completed.'));
      }
    }
  }

  void _measureHeader() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final renderObject = _headerKey.currentContext?.findRenderObject();
      if (renderObject is! RenderBox || !renderObject.hasSize) return;
      if ((renderObject.size.height - _headerHeight).abs() > 1) {
        setState(() => _headerHeight = renderObject.size.height);
      }
    });
  }

  Future<void> _selectSort() async {
    final choice = await options(context, context.t('Sort songs'), [
      for (final sort in _Sort.values)
        if (sort != _Sort.recent || app.recentIds.isNotEmpty)
          (
            value: sort,
            label: context.t(sort.label),
            icon: sort.icon,
            selected: _sort == sort,
          ),
    ]);
    if (mounted && choice != null && choice != _sort) setState(() => _sort = choice);
  }

  List<Track> _songs() {
    final tracks = app.tracks;
    final favorites = tab == CollectionTab.favorites ? app.favorites : null;
    final recentIds = tab == CollectionTab.recent ||
            (tab == CollectionTab.songs && _sort == _Sort.recent)
        ? app.recentIds
        : const <String>[];
    final cached = _songsCache;

    if (_songsCacheTab == tab &&
        _songsCacheSort == _sort &&
        identical(_songsCacheTracks, tracks) &&
        identical(_songsCacheFavorites, favorites) &&
        listEquals(_songsCacheRecentIds, recentIds) &&
        cached != null) {
      return cached;
    }

    List<Track> songs;
    if (tab == CollectionTab.favorites) {
      songs = [...favorites!];
    } else if (tab == CollectionTab.added) {
      songs = [...tracks]
        ..sort((a, b) => b.importOrder.compareTo(a.importOrder));
    } else if (tab == CollectionTab.recent) {
      final byId = {for (final track in tracks) track.id: track};
      songs = recentIds.map((id) => byId[id]).whereType<Track>().toList();
    } else {
      // Normalize each sort key at most once per track per sort.
      final titles = Map<Track, String>.identity();
      final fields = Map<Track, String>.identity();
      String title(Track t) => titles[t] ??= t.title.toLowerCase();
      String field(Track t) => fields[t] ??=
          (_sort == _Sort.artist ? t.artist : t.album).toLowerCase();
      int byTitle(Track a, Track b) => title(a).compareTo(title(b));

      if (tab == CollectionTab.played) {
        songs = tracks.where((song) => song.playCount > 0).toList()
          ..sort((a, b) {
            final count = b.playCount.compareTo(a.playCount);
            return count == 0 ? byTitle(a, b) : count;
          });
      } else {
        final rank = <String, int>{};
        if (_sort == _Sort.recent) {
          for (var index = 0; index < recentIds.length; index++) {
            rank[recentIds[index]] = index;
          }
        }
        songs = [...tracks]
          ..sort((a, b) {
            final result = switch (_sort) {
              _Sort.title => byTitle(a, b),
              _Sort.artist || _Sort.album => field(a).compareTo(field(b)),
              _Sort.date => b.importOrder.compareTo(a.importOrder),
              _Sort.duration => a.durationMs.compareTo(b.durationMs),
              _Sort.recent => (rank[a.id] ?? rank.length).compareTo(
                rank[b.id] ?? rank.length,
              ),
            };
            return result == 0 ? byTitle(a, b) : result;
          });
      }
    }

    _songsCache = List<Track>.unmodifiable(songs);
    _songsCacheTracks = tracks;
    _songsCacheFavorites = favorites;
    _songsCacheRecentIds = List<String>.unmodifiable(recentIds);
    _songsCacheTab = tab;
    _songsCacheSort = _sort;
    return _songsCache!;
  }

  List<MusicGroup> _groups() {
    final tracks = app.tracks;
    if (identical(_groupsCacheTracks, tracks) &&
        _groupsCacheTab == tab &&
        _groupsCache != null) {
      return _groupsCache!;
    }
    _groupsCache = musicGroups(tracks, tab);
    _groupsCacheTracks = tracks;
    _groupsCacheTab = tab;
    return _groupsCache!;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: KeyedSubtree(key: ValueKey(tab), child: _content()),
        ),
        PositionedDirectional(
          top: _headerTop,
          start: 0,
          end: 0,
          child: NotificationListener<SizeChangedLayoutNotification>(
            onNotification: (_) {
              _measureHeader();
              return false;
            },
            child: Padding(
              padding: EdgeInsets.fromLTRB(11, _landscape ? 3 : 5, 11, _landscape ? 4 : 8),
              child: SizeChangedLayoutNotifier(
                child: Glass(
                  key: _headerKey,
                  radius: _landscape ? 21 : 25,
                  elevation: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PageHeader(
                        context.t('Library'),
                        eyebrow: _selectionMode
                            ? '${context.digits(_selectedTrackIds.length)} ${context.t('selected')}'
                            : tracksCount(context, app.tracks.length),
                        includeTopInset: false,
                        compact: _landscape,
                        actions: [_animatedHeaderActions(context)],
                      ),
                      _animatedLibraryFilters(context),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _animatedHeaderActions(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, .10),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        child: child,
      ),
    ),
    child: Row(
      key: ValueKey(_selectionMode),
      mainAxisSize: MainAxisSize.min,
      children: _selectionMode
          ? [
              LiquidIcon(
                tooltip: context.t(
                  _allVisibleSelected ? 'Deselect all' : 'Select all',
                ),
                onPressed: _toggleSelectAll,
                icon: const Icon(Icons.done_all_rounded),
              ),
              LiquidIcon.filledTonal(
                tooltip: context.t('Done'),
                onPressed: _clearSelection,
                icon: const Icon(Icons.close_rounded),
              ),
            ]
          : isLandscapePhoneLayout(context)
          ? []
          : [
              LiquidIcon(
                tooltip: context.t('Search'),
                onPressed: widget.onSearch,
                icon: const Icon(Icons.search_rounded),
              ),
              LiquidIcon.filledTonal(
                tooltip: context.t('Import music'),
                onPressed: widget.onImport,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
    ),
  );

  Widget _animatedLibraryFilters(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 240),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, .08),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        child: child,
      ),
    ),
    child: KeyedSubtree(
      key: ValueKey(_selectionMode),
      child: _selectionMode
          ? _buildSelectionActions(context)
          : _buildCollectionTabs(context),
    ),
  );

  Widget _buildCollectionTabs(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: EdgeInsetsDirectional.fromSTEB(14, 0, 14, _landscape ? 5 : 11),
    child: Row(
      children: [
        for (final item in [
          CollectionTab.songs,
          CollectionTab.albums,
          CollectionTab.favorites,
          CollectionTab.artists,
          CollectionTab.albumArtists,
          CollectionTab.genres,
          CollectionTab.folders,
          CollectionTab.playlists,
          CollectionTab.recent,
          CollectionTab.added,
          CollectionTab.played,
        ])
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 7),
            child: ChoiceChip(
              label: Text(context.t(item.label)),
              labelStyle: context.type.labelLarge?.copyWith(
                color: tab == item
                    ? context.colors.onPrimary
                    : context.colors.onSurfaceVariant,
                fontWeight: tab == item
                    ? FontWeight.w700
                    : FontWeight.w500,
              ),
              selected: tab == item,
              onSelected: (value) {
                if (value) widget.onTab(item);
              },
              showCheckmark: false,
              visualDensity: _landscape
                  ? VisualDensity.compact
                  : VisualDensity.standard,
              materialTapTargetSize: _landscape
                  ? MaterialTapTargetSize.shrinkWrap
                  : MaterialTapTargetSize.padded,
              labelPadding: EdgeInsets.symmetric(
                horizontal: _landscape ? 8 : 12,
              ),
              elevation: 0,
              pressElevation: 0,
              backgroundColor: Colors.transparent,
              selectedColor: context.colors.primary,
              side: BorderSide.none,
              shape: const StadiumBorder(),
            ),
          ),
      ],
    ),
  );

  Widget _content() {
    switch (tab) {
      case CollectionTab.playlists:
        return PlaylistOverview(app: app, topPadding: _contentTop);
      case CollectionTab.albumArtists:
      case CollectionTab.genres:
      case CollectionTab.albums:
      case CollectionTab.artists:
      case CollectionTab.folders:
        final groups = _groups();
        if (groups.isEmpty) {
          if (app.tracks.isNotEmpty) {
            return _empty(
              tab.label,
              'No matching tags were found in your music.',
            );
          }
          return _empty('Your library is waiting', _importIntro, import: true);
        }
        return CustomScrollView(
          key: PageStorageKey(tab),
          slivers: [
            SliverPadding(
              padding: pageInsets.copyWith(top: _contentTop, bottom: pageBottomInset(context)),
              sliver: groupSliver(context, app, tab, groups),
            ),
          ],
        );
      default:
        final songs = _songs();
        if (_visibleSongsTab != tab || _visibleSongsSort != _sort) {
          _visibleSongsTab = tab;
          _visibleSongsSort = _sort;
          _visibleSongCount = songs.length < _songPageSize
              ? songs.length
              : _songPageSize;
        } else if (_visibleSongCount > songs.length) {
          _visibleSongCount = songs.length;
        }
        if (songs.isEmpty) {
          if (tab == CollectionTab.favorites) {
            return _empty(
              'Nothing here yet',
              'Save songs with the heart to find them here.',
            );
          }
          if (tab == CollectionTab.played || tab == CollectionTab.recent) {
            return _empty(
              'Nothing here yet',
              'Your listening history will appear here as you play music.',
            );
          }
          return _empty('Your library is waiting', _importIntro, import: true);
        }
        return NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification.depth == 0 &&
                notification is ScrollUpdateNotification &&
                notification.metrics.axis == Axis.vertical &&
                notification.metrics.extentAfter < 640 &&
                _visibleSongCount < songs.length) {
              final nextCount = _visibleSongCount + _songPageSize;
              setState(() {
                _visibleSongCount = nextCount < songs.length
                    ? nextCount
                    : songs.length;
              });
            }
            return false;
          },
          child: CustomScrollView(
              key: PageStorageKey(tab),
              scrollCacheExtent: const ScrollCacheExtent.pixels(160),
              slivers: [
                SliverPadding(
                  padding: pageInsets.copyWith(top: _contentTop, bottom: 6),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (tab != CollectionTab.songs)
                          SectionTitle(context.t(tab.label)),
                        const SizedBox(height: 7),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Row(
                            children: [
                              playButtons(context, app, songs, compact: true),
                              const Spacer(),
                              LiquidIcon(
                                tooltip: context.t('Play statistics'),
                                onPressed: () => showPlayStatistics(context, app),
                                icon: const Icon(Icons.bar_chart_rounded),
                                size: 48,
                                iconSize: 21,
                              ),
                              LiquidIcon(
                                tooltip: context.t('Sort songs'),
                                onPressed: _selectSort,
                                icon: const Icon(Icons.tune_rounded),
                                size: 48,
                                iconSize: 21,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: pageInsets.copyWith(bottom: pageBottomInset(context)),
                  sliver: _playbackRows(songs),
                ),
              ],
          ),
        );
    }
  }

  // Keep playback updates local to the rows, outside the toolbar and viewport.
  Widget _playbackRows(List<Track> songs) => StreamBuilder<String?>(
    stream: _currentTrackIdStream,
    initialData: app.playback.mediaItem.value?.id,
    builder: (context, currentTrack) => StreamBuilder<bool>(
      stream: _playingStream,
      initialData: app.playback.player.playing,
      builder: (context, playing) => songSliver(
        app,
        songs,
        showAlbum: true,
        selectedTrackIds: _selectedTrackIds,
        onSelectionTap: _toggleSelection,
        onSelectionStart: _startSelection,
        itemCount: _visibleSongCount,
        listenToPlayback: false,
        currentTrackId: currentTrack.data,
        currentTrackPlaying: playing.data == true,
      ),
    ),
  );

  Widget _empty(String title, String detail, {bool import = false}) => ListView(
    padding: pageInsets.copyWith(top: _contentTop, bottom: pageBottomInset(context)),
    children: [
      BlankState(
        icon: tab.icon,
        title: context.t(title),
        detail: context.t(detail),
        action: import
            ? LiquidAction.icon(
                onPressed: widget.onImport,
                icon: const Icon(Icons.add_rounded),
                label: Text(context.t('Import music')),
              )
            : null,
      ),
    ],
  );
}

const _importIntro =
    'Discover device music or choose files and folders to build your library.';

typedef MusicGroup = ({String title, String? subtitle, List<Track> tracks});

List<MusicGroup> musicGroups(List<Track> tracks, CollectionTab category) {
  final groups = <(String, String?), List<Track>>{};
  // A compilation with no stored album artist cannot be reliably merged with
  // another record of the same name; group albums by their stored artist tag.
  for (final song in tracks) {
    final key = switch (category) {
      CollectionTab.albums => (song.album, song.albumArtist ?? song.artist),
      CollectionTab.artists => (song.artist, null),
      CollectionTab.albumArtists => (song.albumArtist ?? '', null),
      CollectionTab.genres => (song.genre ?? '', null),
      CollectionTab.folders => (
        song.sourceFolder ??
            (song.path.startsWith('content:')
                ? 'Unknown folder'
                : p.dirname(song.path)),
        null,
      ),
      _ => throw ArgumentError.value(category),
    };
    if (key.$1.isNotEmpty) (groups[key] ??= []).add(song);
  }
  final list = [
    for (final entry in groups.entries)
      (title: entry.key.$1, subtitle: entry.key.$2, tracks: entry.value),
  ];
  for (final group in list) {
    if (category == CollectionTab.albums) {
      group.tracks.sort((a, b) {
        final number = (a.trackNumber ?? 9999).compareTo(b.trackNumber ?? 9999);
        return number == 0
            ? a.title.toLowerCase().compareTo(b.title.toLowerCase())
            : number;
      });
    }
  }
  return list
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
}

String groupTitle(
  BuildContext context,
  CollectionTab category,
  MusicGroup group,
) => switch (category) {
  CollectionTab.albums => context.album(group.title),
  CollectionTab.artists ||
  CollectionTab.albumArtists => context.artist(group.title),
  CollectionTab.folders =>
    group.title == 'Unknown folder'
        ? context.t(group.title)
        : (p.basename(group.title).isEmpty
              ? group.title
              : p.basename(group.title)),
  _ => group.title,
};

String groupDetail(
  BuildContext context,
  CollectionTab category,
  MusicGroup group,
) => switch (category) {
  CollectionTab.albums =>
    '${context.artist(group.subtitle)} · ${tracksCount(context, group.tracks.length)}',
  CollectionTab.folders =>
    group.title == 'Unknown folder' ? context.t(group.title) : group.title,
  _ => tracksCount(context, group.tracks.length),
};

Widget groupSliver(
  BuildContext context,
  AppController app,
  CollectionTab category,
  List<MusicGroup> groups,
) {
  if (category == CollectionTab.folders) {
    return SliverList.builder(
      itemCount: groups.length,
      itemBuilder: (context, index) =>
          groupTile(context, app, category, groups[index]),
    );
  }
  final width = MediaQuery.sizeOf(context).width;
  final extent = ((width - 52) / 2 + 70).clamp(174.0, 270.0).toDouble();
  final decodeSize = ((extent - 70) * MediaQuery.devicePixelRatioOf(context))
      .ceil().clamp(160, 480).toInt();
  return SliverGrid.builder(
    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 255,
      mainAxisSpacing: 14,
      crossAxisSpacing: 12,
      mainAxisExtent: extent,
    ),
    itemCount: groups.length,
    itemBuilder: (context, index) {
      final group = groups[index];
      return withoutTapFeedback(context, Material(
        color: context.colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => openGroup(context, app, category, group),
          child: Padding(
            padding: const EdgeInsets.all(9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: Artwork(
                        path: coverOf(group.tracks),
                        radius: category == CollectionTab.artists ? 180 : 15,
                        decodeSize: decodeSize,
                        icon: category.icon,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  groupTitle(context, category, group),
                  style: context.type.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  groupDetail(context, category, group),
                  style: context.muted,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ));
    },
  );
}

Widget groupTile(
  BuildContext context,
  AppController app,
  CollectionTab category,
  MusicGroup group,
) => withoutTapFeedback(context, Card(
  elevation: 0,
  margin: const EdgeInsets.only(bottom: 4),
  child: ListTile(
    leading: SizedBox.square(
      dimension: 44,
      child: Artwork(
        path: category == CollectionTab.folders ? null : coverOf(group.tracks),
        radius: category == CollectionTab.artists ? 24 : 12,
        icon: category.icon,
      ),
    ),
    title: Text(
      groupTitle(context, category, group),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    subtitle: Text(
      groupDetail(context, category, group),
      style: context.muted,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textDirection: category == CollectionTab.folders
          ? TextDirection.ltr
          : null,
    ),
    trailing: Icon(
      context.persian
          ? Icons.chevron_left_rounded
          : Icons.chevron_right_rounded,
    ),
    onTap: () => openGroup(context, app, category, group),
  ),
));

void openGroup(
  BuildContext context,
  AppController app,
  CollectionTab category,
  MusicGroup group,
) {
  present<void>(
    context,
    ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final current = {for (final track in app.tracks) track.id: track};
        final songs = group.tracks
            .map((track) => current[track.id])
            .whereType<Track>()
            .toList();
        return DetailPage(
          title: context.t(category.label),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: pageInsets.copyWith(bottom: 4),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 226),
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: Artwork(
                              path: coverOf(songs),
                              radius: category == CollectionTab.artists
                                  ? 140
                                  : 22,
                              decodeSize: 680,
                              icon: category.icon,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        groupTitle(context, category, group),
                        style: context.type.headlineSmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        groupDetail(context, category, group),
                        style: context.muted,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 12),
                      playButtons(context, app, songs),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: pageInsets.copyWith(bottom: pageBottomInset(context)),
                sliver: songSliver(
                  app,
                  songs,
                  showAlbum: category != CollectionTab.albums,
                ),
              ),
            ],
          ),
        );
      },
    ),
    animate: false,
  );
}

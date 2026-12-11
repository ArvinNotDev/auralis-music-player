// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;

import '../app/glass_appearance.dart';
import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/track.dart';
import 'components.dart';
import 'playlists.dart';
import 'tracks.dart';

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
  AppController get app => widget.app;
  CollectionTab get tab => widget.tab;
  double get _headerTop => MediaQuery.paddingOf(context).top + 5;
  double get _contentTop => _headerTop + _headerHeight + 8;

  List<CollectionTab> get _visibleTabs {
    final tabs = <CollectionTab>[
      CollectionTab.songs,
      CollectionTab.albums,
      CollectionTab.favorites,
      CollectionTab.artists,
      CollectionTab.albumArtists,
      CollectionTab.genres,
      CollectionTab.folders,
      CollectionTab.playlists,
    ];
    if (!tabs.contains(tab)) tabs.add(tab);
    return tabs;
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
    if (mounted && choice != null) setState(() => _sort = choice);
  }

  List<Track> _songs() {
    final recent = app.recentIds;
    final rank = {for (var i = 0; i < recent.length; i++) recent[i]: i};
    final byId = {for (final track in app.tracks) track.id: track};
    int byTitle(Track a, Track b) =>
        a.title.toLowerCase().compareTo(b.title.toLowerCase());
    final added = [...app.tracks]
      ..sort((a, b) => b.importOrder.compareTo(a.importOrder));
    final played = app.tracks.where((song) => song.playCount > 0).toList()
      ..sort((a, b) {
        final count = b.playCount.compareTo(a.playCount);
        return count == 0 ? byTitle(a, b) : count;
      });
    if (tab == CollectionTab.added) return added;
    if (tab == CollectionTab.played) return played;
    if (tab == CollectionTab.recent) {
      return recent.map((id) => byId[id]).whereType<Track>().toList();
    }
    final songs = [
      ...(tab == CollectionTab.favorites ? app.favorites : app.tracks),
    ];
    if (tab == CollectionTab.favorites) return songs;
    return songs..sort((a, b) {
      final result = switch (_sort) {
        _Sort.title => byTitle(a, b),
        _Sort.artist => a.artist.toLowerCase().compareTo(
          b.artist.toLowerCase(),
        ),
        _Sort.album => a.album.toLowerCase().compareTo(b.album.toLowerCase()),
        _Sort.date => b.importOrder.compareTo(a.importOrder),
        _Sort.duration => a.durationMs.compareTo(b.durationMs),
        _Sort.recent => (rank[a.id] ?? rank.length).compareTo(
          rank[b.id] ?? rank.length,
        ),
      };
      return result == 0 ? byTitle(a, b) : result;
    });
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
              padding: const EdgeInsets.fromLTRB(11, 5, 11, 8),
              child: SizeChangedLayoutNotifier(
                child: Stack(
                  key: _headerKey,
                  fit: StackFit.passthrough,
                  children: [
                    Positioned.fill(
                      child: Glass(
                        radius: 25,
                        blur: true,
                        elevation: false,
                        child: const SizedBox.expand(),
                      ),
                    ),
                    Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PageHeader(
                        context.t('Library'),
                        eyebrow: context.t('Local library'),
                        includeTopInset: false,
                        actions: [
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
                      if (AuralisGlassAppearance.isLiquid(context))
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            12,
                            0,
                            12,
                            11,
                          ),
                          child: liquid.GlassSegmentedControl.scrollable(
                            segments: [
                              for (final item in _visibleTabs)
                                liquid.GlassSegment(
                                  id: item.name,
                                  label: context.t(item.label),
                                  icon: Icon(item.icon),
                                ),
                            ],
                            selectedIndex: _visibleTabs.indexOf(tab),
                            onSegmentSelected: (index) =>
                                widget.onTab(_visibleTabs[index]),
                            height: 43,
                            labelPadding: const EdgeInsets.symmetric(
                              horizontal: 11,
                            ),
                            selectedIconColor: context.colors.primary,
                            unselectedIconColor:
                                context.colors.onSurfaceVariant,
                            indicatorColor:
                                context.colors.primary.withValues(alpha: .16),
                            quality: liquid.GlassQuality.standard,
                            useOwnLayer: true,
                            indicatorPinchStrength: .2,
                            maskingQuality: liquid.MaskingQuality.off,
                          ),
                        )
                      else
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            14,
                            0,
                            14,
                            11,
                          ),
                          child: Row(
                            children: [
                              for (final item in _visibleTabs)
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 7,
                                  ),
                                  child: ChoiceChip(
                                    label: Text(context.t(item.label)),
                                    selected: tab == item,
                                    onSelected: (_) => widget.onTab(item),
                                    showCheckmark: false,
                                    selectedColor: context.colors.primary
                                        .withValues(alpha: .13),
                                    side: BorderSide(
                                      color: tab == item
                                          ? context.colors.primary.withValues(
                                              alpha: .38,
                                            )
                                          : context.colors.outlineVariant,
                                    ),
                                    shape: const StadiumBorder(),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  ],
                ),
              ),
            ),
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
        final groups = musicGroups(app.tracks, tab);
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
              padding: pageInsets.copyWith(top: _contentTop, bottom: 170),
              sliver: groupSliver(context, app, tab, groups),
            ),
          ],
        );
      default:
        final songs = _songs();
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
        return CustomScrollView(
          key: PageStorageKey(tab),
          slivers: [
            SliverPadding(
              padding: pageInsets.copyWith(top: _contentTop, bottom: 6),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (tab != CollectionTab.songs)
                      SectionTitle(context.t(tab.label)),
                    Text(
                      tracksCount(context, songs.length),
                      style: context.muted,
                    ),
                    const SizedBox(height: 7),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        children: [
                          playButtons(context, app, songs, compact: true),
                          const Spacer(),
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
              padding: pageInsets.copyWith(bottom: 170),
              sliver: songSliver(app, songs, showAlbum: true),
            ),
          ],
        );
    }
  }

  Widget _empty(String title, String detail, {bool import = false}) => ListView(
    padding: pageInsets.copyWith(top: _contentTop, bottom: 170),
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
  return SliverGrid.builder(
    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 255,
      mainAxisSpacing: 14,
      crossAxisSpacing: 12,
      mainAxisExtent: ((MediaQuery.sizeOf(context).width - 52) / 2 + 70)
          .clamp(174.0, 270.0)
          .toDouble(),
    ),
    itemCount: groups.length,
    itemBuilder: (context, index) {
      final group = groups[index];
      return Material(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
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
                        decodeSize: 480,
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
      );
    },
  );
}

Widget groupTile(
  BuildContext context,
  AppController app,
  CollectionTab category,
  MusicGroup group,
) => Card(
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
);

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
                padding: pageInsets.copyWith(bottom: 170),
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
  );
}

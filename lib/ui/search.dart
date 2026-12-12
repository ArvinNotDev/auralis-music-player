// ignore: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/track.dart';
import 'components.dart';
import 'library.dart';
import 'playlists.dart';
import 'tracks.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({required this.app, super.key});
  final AppController app;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

String _foldSearchText(String text) => musicSearchKey(text);

class _SearchIndex {
  _SearchIndex(List<Track> tracks, List<Map<String, Object?>> playlists)
    : trackSource = tracks,
      playlistSource = playlists,
      songs = tracks
          .map(
            (track) => (
              track: track,
              title: _foldSearchText(track.title),
              fileName: _foldSearchText(
                track.fileName ?? p.basename(track.path),
              ),
            ),
          )
          .toList(growable: false),
      artists = musicGroups(tracks, CollectionTab.artists),
      albums = musicGroups(tracks, CollectionTab.albums),
      playlistEntries = playlists
          .map(
            (row) => (
              row: row,
              name: _foldSearchText(row['name']! as String),
            ),
          )
          .toList(growable: false);

  final List<Track> trackSource;
  final List<Map<String, Object?>> playlistSource;
  final List<({Track track, String title, String fileName})> songs;
  final List<MusicGroup> artists;
  final List<MusicGroup> albums;
  final List<({Map<String, Object?> row, String name})> playlistEntries;
}

class _SearchPageState extends State<SearchPage> {
  final _input = TextEditingController();
  String _query = '';
  Timer? _queryDebounce;
  _SearchIndex? _index;
  final _focus = FocusNode();
  final _matches = <String, String>{};
  (_SearchIndex, String, Locale)? _lastKey;
  (List<Track>, List<MusicGroup>, List<MusicGroup>, List<Map<String, Object?>>)? _lastResults;

  @override
  void dispose() {
    _queryDebounce?.cancel();
    _focus.dispose();
    _input.dispose();
    super.dispose();
  }

  _SearchIndex get _searchIndex {
    final tracks = widget.app.tracks;
    final playlists = widget.app.playlists;
    final current = _index;
    if (current == null ||
        !identical(current.trackSource, tracks) ||
        !identical(current.playlistSource, playlists)) {
      _matches.clear();
      _index = _SearchIndex(tracks, playlists);
    }
    return _index!;
  }

  void _queueSearch(String text) {
    final next = _foldSearchText(text);
    _queryDebounce?.cancel();

    if (next.isEmpty) {
      if (_query.isNotEmpty) setState(() => _query = '');
      return;
    }
    if (next == _query) return;

    _queryDebounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted || _query == next) return;
      setState(() => _query = next);
    });
  }

  void _submitSearch(String text) {
    _queryDebounce?.cancel();
    final next = _foldSearchText(text);
    if (_query != next) setState(() => _query = next);
    FocusScope.of(context).unfocus();
  }

  void _clearSearch() {
    _queryDebounce?.cancel();
    _input.clear();
    _focus.requestFocus();
    if (_query.isNotEmpty) setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      PageHeader(context.t('Search'), eyebrow: context.t('Local library')),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        child: TextField(
          controller: _input,
          focusNode: _focus,
          autocorrect: false,
          onChanged: _queueSearch,
          onSubmitted: _submitSearch,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: context.t('Search your music'),
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _input,
              builder: (context, value, _) => value.text.isEmpty ? const SizedBox.square(dimension: 48) : LiquidIcon(
                tooltip: context.t('Clear search'), onPressed: _clearSearch, icon: const Icon(Icons.close_rounded),
              ),
            ),
          ),
        ),
      ),
      Expanded(
        child: ListenableBuilder(
          listenable: widget.app,
          builder: (context, _) => _results(context),
        ),
      ),
    ],
  );

  Widget _results(BuildContext context) {
    if (_query.isEmpty) {
      return _empty(
        context,
        'Find something to play',
        'Search by song, artist, album, playlist, or file name.',
      );
    }

    final index = _searchIndex;
    final key = (index, _query, Localizations.localeOf(context));
    if (_lastKey != key) {
    bool matches(String item) => _matches.putIfAbsent(item, () => _foldSearchText(item)).contains(_query);
    final songs = index.songs
        .where(
          (entry) =>
              entry.title.contains(_query) || entry.fileName.contains(_query),
        )
        .map((entry) => entry.track)
        .toList(growable: false);
    final artists = index.artists
        .where(
          (group) =>
              matches(groupTitle(context, CollectionTab.artists, group)),
        )
        .toList(growable: false);
    final albums = index.albums
        .where(
          (group) => matches(groupTitle(context, CollectionTab.albums, group)),
        )
        .toList(growable: false);
    final playlists = index.playlistEntries
        .where((entry) => entry.name.contains(_query))
        .map((entry) => entry.row)
        .toList(growable: false);

    _lastResults = (songs, artists, albums, playlists);
    _lastKey = key;
    }
    final (songs, artists, albums, playlists) = _lastResults!;
    if (songs.isEmpty &&
        artists.isEmpty &&
        albums.isEmpty &&
        playlists.isEmpty) {
      return _empty(
        context,
        'No results',
        'Try a different spelling or search for another title.',
      );
    }

    return CustomScrollView(
      key: ValueKey(_query),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (songs.isNotEmpty) ...[
          _heading(context, 'Songs', songs.length),
          SliverPadding(
            padding: pageInsets.copyWith(bottom: 0),
            sliver: songSliver(widget.app, songs, showAlbum: true),
          ),
        ],
        for (final (tab, groups) in [
          (CollectionTab.artists, artists),
          (CollectionTab.albums, albums),
        ])
          if (groups.isNotEmpty) ...[
            _heading(context, tab.label, groups.length),
            SliverPadding(
              padding: pageInsets.copyWith(bottom: 0),
              sliver: SliverList.builder(
                itemCount: groups.length,
                itemBuilder: (context, index) =>
                    groupTile(context, widget.app, tab, groups[index]),
              ),
            ),
          ],
        if (playlists.isNotEmpty) ...[
          _heading(context, 'Playlists', playlists.length),
          SliverPadding(
            padding: pageInsets.copyWith(bottom: 0),
            sliver: SliverList.builder(
              itemCount: playlists.length,
              itemBuilder: (context, index) =>
                  playlistTile(context, widget.app, playlists[index]),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: _KeyboardBottomSpacer(height: 170)),
      ],
    );
  }

  Widget _heading(BuildContext context, String label, int count) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    sliver: SliverToBoxAdapter(child: SectionTitle(context.t(label), action: MetricPill(context.digits(count), active: true))),
  );

  Widget _empty(BuildContext context, String title, String detail) => ListView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: pageInsets.copyWith(bottom: 0),
    children: [
      BlankState(
        icon: Icons.manage_search_rounded,
        title: context.t(title),
        detail: context.t(detail),
      ),
      const _KeyboardBottomSpacer(height: 170),
    ],
  );
}

class _KeyboardBottomSpacer extends StatelessWidget {
  const _KeyboardBottomSpacer({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height + MediaQuery.viewInsetsOf(context).bottom,
  );
}

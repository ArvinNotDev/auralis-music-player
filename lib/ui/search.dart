// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;

import '../app/glass_appearance.dart';
import '../app/strings.dart';
import '../music/app_controller.dart';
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

class _SearchPageState extends State<SearchPage> {
  final _input = TextEditingController();
  String _query = '';

  static String _fold(String text) => text
      .toLowerCase()
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll('\u200c', '')
      .trim();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.app,
    builder: (context, _) => Column(
      children: [
        PageHeader(context.t('Search'), eyebrow: context.t('Local library')),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: AuralisGlassAppearance.isLiquid(context)
              ? liquid.GlassTextField.search(
                  controller: _input,
                  placeholder: context.t('Search your music'),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: context.colors.onSurfaceVariant,
                  ),
                  suffixIcon: _input.text.isEmpty
                      ? null
                      : const Icon(Icons.close_rounded),
                  suffixSemanticLabel: context.t('Clear search'),
                  onSuffixTap: () {
                    _input.clear();
                    setState(() => _query = '');
                  },
                  onChanged: (text) =>
                      setState(() => _query = _fold(text)),
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                  textStyle:
                      context.type.bodyLarge?.copyWith(color: context.colors.onSurface),
                  placeholderStyle: context.muted,
                  height: 50,
                  useOwnLayer: true,
                  quality: liquid.GlassQuality.standard,
                )
              : TextField(
                  controller: _input,
                  onChanged: (text) => setState(() => _query = _fold(text)),
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: context.t('Search your music'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _input.text.isEmpty
                        ? null
                        : LiquidIcon(
                            tooltip: context.t('Clear search'),
                            onPressed: () {
                              _input.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                  ),
                ),
        ),
        Expanded(child: _results(context)),
      ],
    ),
  );

  Widget _results(BuildContext context) {
    if (_query.isEmpty) {
      return _empty(
        context,
        'Find something to play',
        'Search by song, artist, album, playlist, or file name.',
      );
    }
    final app = widget.app;
    bool matches(String item) => _fold(item).contains(_query);
    final songs = app.tracks
        .where(
          (track) =>
              matches(track.title) ||
              matches(track.fileName ?? p.basename(track.path)),
        )
        .toList();
    final artists = musicGroups(app.tracks, CollectionTab.artists)
        .where(
          (group) => matches(groupTitle(context, CollectionTab.artists, group)),
        )
        .toList();
    final albums = musicGroups(app.tracks, CollectionTab.albums)
        .where(
          (group) => matches(groupTitle(context, CollectionTab.albums, group)),
        )
        .toList();
    final playlists = app.playlists
        .where((row) => matches(row['name']! as String))
        .toList();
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
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (songs.isNotEmpty) ...[
          _heading(context, 'Songs'),
          SliverPadding(
            padding: pageInsets.copyWith(bottom: 0),
            sliver: songSliver(app, songs, showAlbum: true),
          ),
        ],
        for (final (tab, groups) in [
          (CollectionTab.artists, artists),
          (CollectionTab.albums, albums),
        ])
          if (groups.isNotEmpty) ...[
            _heading(context, tab.label),
            SliverPadding(
              padding: pageInsets.copyWith(bottom: 0),
              sliver: SliverList.builder(
                itemCount: groups.length,
                itemBuilder: (context, index) =>
                    groupTile(context, app, tab, groups[index]),
              ),
            ),
          ],
        if (playlists.isNotEmpty) ...[
          _heading(context, 'Playlists'),
          SliverPadding(
            padding: pageInsets.copyWith(bottom: 0),
            sliver: SliverList.builder(
              itemCount: playlists.length,
              itemBuilder: (context, index) =>
                  playlistTile(context, app, playlists[index]),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 170)),
      ],
    );
  }

  Widget _heading(BuildContext context, String label) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    sliver: SliverToBoxAdapter(child: SectionTitle(context.t(label))),
  );

  Widget _empty(BuildContext context, String title, String detail) => ListView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: pageInsets.copyWith(bottom: 170),
    children: [
      BlankState(
        icon: Icons.manage_search_rounded,
        title: context.t(title),
        detail: context.t(detail),
      ),
    ],
  );
}

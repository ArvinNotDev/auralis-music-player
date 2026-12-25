// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/track.dart';
import 'components.dart';
import 'tracks.dart';

class PlaylistOverview extends StatelessWidget {
  const PlaylistOverview({
    required this.app,
    this.showHeader = false,
    this.topPadding = 0,
    super.key,
  });
  final AppController app;
  final bool showHeader;
  final double topPadding;

  Future<void> _create(BuildContext context) async {
    final name = await playlistName(context);
    if (name == null || !context.mounted) return;
    await attempt(context, () async {
      final id = await app.createPlaylist(name);
      if (context.mounted && id != null) openPlaylist(context, app, id);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => Column(
      children: [
        if (showHeader)
          PageHeader(
            context.t('Playlists'),
            eyebrow: context.t('Local library'),
            actions: [
              LiquidIcon.filledTonal(
                tooltip: context.t('New playlist'),
                onPressed: () => _create(context),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        Expanded(
          child: app.playlists.isEmpty
              ? ListView(
                  padding: pageInsets.copyWith(
                    top: topPadding > 0 ? topPadding : pageInsets.top,
                    bottom: pageBottomInset(context),
                  ),
                  children: [
                    BlankState(
                      icon: Icons.queue_music_rounded,
                      title: context.t('No playlists yet'),
                      detail: context.t(
                        'Save a set for a mood, a moment, or a long drive.',
                      ),
                      action: LiquidAction.icon(
                        onPressed: () => _create(context),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(context.t('New playlist')),
                      ),
                    ),
                  ],
                )
              : CustomScrollView(
                  key: PageStorageKey(
                    showHeader ? 'playlist-tab' : 'library-playlists',
                  ),
                  slivers: [
                    if (!showHeader)
                      SliverPadding(
                        padding: pageInsets.copyWith(
                          top: topPadding > 0 ? topPadding : pageInsets.top,
                          bottom: 6,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: LiquidAction.icon(
                              secondary: true,
                              onPressed: () => _create(context),
                              icon: const Icon(Icons.add_rounded),
                              label: Text(context.t('New playlist')),
                            ),
                          ),
                        ),
                      ),
                    SliverPadding(
                      padding: pageInsets.copyWith(bottom: pageBottomInset(context)),
                      sliver: SliverGrid.builder(
                        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 245,
                          mainAxisSpacing: 13,
                          crossAxisSpacing: 12,
                          mainAxisExtent:
                              ((MediaQuery.sizeOf(context).width - 52) / 2 + 66)
                                  .clamp(175.0, 272.0)
                                  .toDouble(),
                        ),
                        itemCount: app.playlists.length,
                        itemBuilder: (context, index) {
                          final playlist = app.playlists[index];
                          final id = playlist['id']! as String;
                          final name = playlist['name']! as String;
                          final songs = app.playlistTracks[id] ?? const [];
                          return withoutTapFeedback(context, Glass(
                            radius: 23,
                            role: GlassRole.repeatedContent,
                            elevation: false,
                            child: LiquidPress(
                              radius: 23,
                              onTap: () => openPlaylist(context, app, id),
                              child: Padding(
                                padding: const EdgeInsets.all(9),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Center(
                                        child: AspectRatio(
                                          aspectRatio: 1,
                                          child: PlaylistCover(songs),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      name,
                                      style: context.type.titleMedium,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      tracksCount(context, songs.length),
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
                      ),
                    ),
                  ],
                ),
        ),
      ],
    ),
  );
}

Future<void> openPlaylist(BuildContext context, AppController app, String id) =>
    present<void>(
      context,
      _PlaylistDetails(app: app, id: id),
      animate: false,
    );

Widget playlistTile(
  BuildContext context,
  AppController app,
  Map<String, Object?> playlist,
) {
  final id = playlist['id']! as String;
  final tracks = app.playlistTracks[id] ?? const [];
  return withoutTapFeedback(context, Card(
    margin: const EdgeInsets.only(bottom: 3),
    child: ListTile(
      leading: SizedBox.square(dimension: 48, child: PlaylistCover(tracks)),
      title: Text(
        playlist['name']! as String,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(tracksCount(context, tracks.length), style: context.muted),
      trailing: Icon(
        context.persian
            ? Icons.chevron_left_rounded
            : Icons.chevron_right_rounded,
      ),
      onTap: () => openPlaylist(context, app, id),
    ),
  ));
}

enum _PlaylistAction { rename, delete }

class _PlaylistDetails extends StatelessWidget {
  const _PlaylistDetails({required this.app, required this.id});
  final AppController app;
  final String id;

  Future<void> _more(BuildContext context, String name) async {
    final action = await options(context, name, [
      (
        value: _PlaylistAction.rename,
        label: context.t('Rename playlist'),
        icon: Icons.edit_outlined,
        selected: false,
      ),
      (
        value: _PlaylistAction.delete,
        label: context.t('Delete'),
        icon: Icons.delete_outline_rounded,
        selected: false,
      ),
    ]);
    if (!context.mounted || action == null) return;
    if (action == _PlaylistAction.rename) {
      final updated = await playlistName(context, initial: name);
      if (context.mounted && updated != null) {
        await attempt(context, () => app.renamePlaylist(id, updated));
      }
    } else {
      final accepted = await confirm(
        context,
        context.t('Delete playlist?'),
        context.t('Your music files will stay on this device.'),
        context.t('Delete'),
      );
      if (!context.mounted || !accepted) return;
      await attempt(context, () async {
        await app.deletePlaylist(id);
        if (context.mounted) Navigator.pop(context);
      });
    }
  }

  Future<void> _add(BuildContext context) => sheet<void>(
    context,
    context.t('Add tracks'),
    (context, scrollController) => _AddTracks(
      app: app,
      id: id,
      scrollController: scrollController,
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final playlist = app.playlists
          .where((playlist) => playlist['id'] == id)
          .firstOrNull;
      final name = playlist?['name'] as String? ?? context.t('Playlists');
      final byId = {for (final track in app.tracks) track.id: track};
      final tracks = (app.playlistTracks[id] ?? const <Track>[])
          .map((track) => byId[track.id] ?? track)
          .toList();
      return DetailPage(
        title: context.t('Playlists'),
        actions: [
          if (playlist != null)
            IconButton(
              tooltip: context.t('More options'),
              onPressed: () => _more(context, name),
              icon: const Icon(Icons.more_horiz_rounded),
            ),
        ],
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: pageInsets.copyWith(bottom: 6),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 232),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: PlaylistCover(tracks),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      name,
                      style: context.type.headlineLarge,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tracksCount(context, tracks.length),
                      style: context.muted,
                    ),
                    const SizedBox(height: 10),
                    if (tracks.isNotEmpty) playButtons(context, app, tracks),
                    if (playlist != null)
                      TextButton.icon(
                        onPressed: () => _add(context),
                        icon: const Icon(Icons.playlist_add_rounded),
                        label: Text(context.t('Add tracks')),
                      ),
                    if (tracks.isEmpty)
                      BlankState(
                        icon: Icons.queue_music_rounded,
                        title: context.t('This playlist is empty'),
                        detail: context.t(
                          'Add songs from your library to make it yours.',
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (tracks.isNotEmpty)
              SliverPadding(
                padding: pageInsets.copyWith(bottom: pageBottomInset(context)),
                sliver: songSliver(app, tracks, playlistId: id),
              ),
          ],
        ),
      );
    },
  );
}

class _AddTracks extends StatefulWidget {
  const _AddTracks({
    required this.app,
    required this.id,
    required this.scrollController,
  });
  final AppController app;
  final String id;
  final ScrollController scrollController;
  @override
  State<_AddTracks> createState() => _AddTracksState();
}

class _AddTracksState extends State<_AddTracks> {
  String _query = '';
  bool _saving = false;

  final _input = TextEditingController();
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _add(Track track) async {
    if (_saving) return;
    setState(() => _saving = true);
    await attempt(context, () => widget.app.addToPlaylist(widget.id, track));
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.app,
    builder: (context, _) {
      final ids =
          widget.app.playlistTracks[widget.id]
              ?.map((track) => track.id)
              .toSet() ??
          const <String>{};
      final tracks = <Track>[];
      var hasAvailable = false;
      for (final song in widget.app.tracks) {
        if (ids.contains(song.id)) continue;
        hasAvailable = true;
        if (_query.isEmpty || musicSearchKey(song.title).contains(_query) || musicSearchKey(song.artist).contains(_query)) {
          tracks.add(song);
        }
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasAvailable)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              child: TextField(
                controller: _input,
                autocorrect: false,
                onChanged: (value) => setState(() => _query = musicSearchKey(value)),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _input.text.isEmpty ? null : LiquidIcon(tooltip: context.t('Clear search'), onPressed: () { _input.clear(); setState(() => _query = ''); }, icon: const Icon(Icons.close_rounded)),
                  hintText: context.t('Search your music'),
                ),
              ),
            ),
          SizedBox(height: 3, child: _saving ? const LinearProgressIndicator() : null),
          Flexible(
            child: tracks.isEmpty
                ? ListView(
                    controller: widget.scrollController,
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(12),
                    children: [
                      BlankState(
                        icon: Icons.library_music_outlined,
                        title: context.t(
                          hasAvailable
                              ? 'No results'
                              : 'Nothing here yet',
                        ),
                        detail: context.t(
                          widget.app.tracks.isEmpty
                              ? 'Choose audio files or a folder on this device to start your collection.'
                              : !hasAvailable
                              ? 'All library tracks are already in this playlist.'
                              : 'Try a different spelling or search for another title.',
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    controller: widget.scrollController,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.only(bottom: 10),
                    itemCount: tracks.length,
                    itemBuilder: (context, index) {
                      final track = tracks[index];
                      return withoutTapFeedback(context, ListTile(
                        enabled: !_saving,
                        leading: SizedBox.square(
                          dimension: 43,
                          child: Artwork(path: track.artworkPath, decodeSize: 144),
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
                        ),
                        trailing: Icon(
                          Icons.add_circle_outline_rounded,
                          color: context.colors.primary,
                        ),
                        onTap: _saving ? null : () => _add(track),
                      ));
                    },
                  ),
          ),
        ],
      );
    },
  );
}

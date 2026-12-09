import 'dart:io';

import 'package:audio_service/audio_service.dart';
// Flutter 3.50 temporarily deprecates the material library while its
// replacement package settles; the Material 3 widgets used here remain stable.
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import 'app/auralis_theme.dart';
import 'music/app_controller.dart';
import 'music/track.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = await initializeApp();
  runApp(AuralisApp(controller: controller));
}

class AuralisApp extends StatelessWidget {
  const AuralisApp({required this.controller, super.key});
  final AppController controller;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => MaterialApp(
      title: 'Auralis',
      debugShowCheckedModeBanner: false,
      theme: controller.themePreset.themeData,
      home: AuralisShell(controller: controller),
    ),
  );
}

enum _Page { home, songs, favorites, playlists }

class AuralisShell extends StatefulWidget {
  const AuralisShell({required this.controller, super.key});
  final AppController controller;

  @override
  State<AuralisShell> createState() => _AuralisShellState();
}

class _AuralisShellState extends State<AuralisShell> {
  _Page _page = _Page.home;
  String _query = '';
  String? _selectedPlaylist;

  AppController get app => widget.controller;

  @override
  Widget build(BuildContext context) {
    final destinations = <(_Page, IconData, String)>[
      (_Page.home, Icons.grid_view_rounded, 'Overview'),
      (_Page.songs, Icons.music_note_rounded, 'Songs'),
      (_Page.favorites, Icons.favorite_rounded, 'Favorites'),
      (_Page.playlists, Icons.queue_music_rounded, 'Playlists'),
    ];
    final selectedIndex = destinations.indexWhere((item) => item.$1 == _page);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _topBar(),
            Expanded(child: _content()),
            _NowPlayingBar(
              app: app,
              onOpenQueue: _showQueue,
              onOpenPlayer: _showNowPlaying,
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _page = destinations[index].$1),
        destinations: destinations
            .map(
              (item) =>
                  NavigationDestination(icon: Icon(item.$2), label: item.$3),
            )
            .toList(),
      ),
    );
  }

  Widget _topBar() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
    child: Row(
      children: [
        if (_page == _Page.playlists && _selectedPlaylist != null)
          IconButton(
            tooltip: 'Back to playlists',
            onPressed: () => setState(() => _selectedPlaylist = null),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
        if (_selectedPlaylist == null) ...[
          Icon(
            Icons.graphic_eq_rounded,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            _title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        const Spacer(),
        SizedBox(
          width: MediaQuery.sizeOf(context).width < 400
              ? 96
              : MediaQuery.sizeOf(context).width < 520
              ? 132
              : 250,
          height: 42,
          child: SearchBar(
            leading: const Icon(Icons.search_rounded),
            hintText: 'Search your music',
            onChanged: (value) => setState(() => _query = value),
            elevation: const WidgetStatePropertyAll(0),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Import music files',
          onPressed: app.importFiles,
          icon: const Icon(Icons.library_add_rounded),
        ),
        PopupMenuButton<String>(
          tooltip: 'Appearance and library settings',
          onSelected: (value) {
            if (value == 'appearance') _showAppearance();
            if (value == 'folder') app.importFolder();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: 'appearance',
              child: Row(
                children: [
                  Icon(Icons.palette_outlined),
                  SizedBox(width: 12),
                  Text('Appearance'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'folder',
              child: Row(
                children: [
                  Icon(Icons.folder_open_rounded),
                  SizedBox(width: 12),
                  Text('Import folder'),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );

  String get _title {
    if (_page == _Page.playlists && _selectedPlaylist != null) {
      final playlist = app.playlists
          .where((p) => p['id'] == _selectedPlaylist)
          .firstOrNull;
      return playlist?['name'] as String? ?? 'Playlist';
    }
    return switch (_page) {
      _Page.home => 'Overview',
      _Page.songs => 'Songs',
      _Page.favorites => 'Favorites',
      _Page.playlists => 'Playlists',
    };
  }

  Widget _content() {
    if (app.importing) return const Center(child: CircularProgressIndicator());
    if (app.importError != null) return Center(child: Text(app.importError!));
    if (_page == _Page.home && _query.isEmpty) return _overview();
    if (_page == _Page.playlists && _selectedPlaylist == null) {
      return _playlistsView();
    }
    if (_page == _Page.playlists && _selectedPlaylist != null) {
      return FutureBuilder<List<Track>>(
        future: app.library.playlistTracks(_selectedPlaylist!),
        builder: (context, snapshot) => _trackList(
          snapshot.data ?? const [],
          canAdd: false,
          playlistId: _selectedPlaylist,
        ),
      );
    }
    final source = _page == _Page.favorites ? app.favorites : app.tracks;
    final filtered = source.where((track) {
      final query = _query.toLowerCase();
      return track.title.toLowerCase().contains(query) ||
          track.artist.toLowerCase().contains(query) ||
          track.album.toLowerCase().contains(query);
    }).toList();
    return _trackList(filtered);
  }

  Widget _overview() {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          constraints.maxWidth < 600 ? 20 : 32,
          18,
          32,
          28,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'A little more room\nfor the music you love.',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.12,
                letterSpacing: -1,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Your personal library, ready when you are.',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _stat('Songs', app.tracks.length, Icons.music_note_rounded),
                _stat(
                  'Favorites',
                  app.favorites.length,
                  Icons.favorite_rounded,
                ),
                _stat(
                  'Playlists',
                  app.playlists.length,
                  Icons.queue_music_rounded,
                ),
              ],
            ),
            const SizedBox(height: 28),
            Row(
              children: [
                Text(
                  'Recently added',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                FilledButton.tonalIcon(
                  onPressed: app.importFiles,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add music'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (app.tracks.isEmpty)
              _emptyLibrary()
            else
              _trackList(app.tracks.take(12).toList(), embedded: true),
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, int value, IconData icon) => SizedBox(
    width: 190,
    height: 76,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(child: Text(label)),
            Text(
              '$value',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _emptyLibrary() {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 250),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.library_music_rounded, size: 38, color: colors.primary),
          const SizedBox(height: 12),
          Text(
            'Your library is waiting',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text('Import audio files or choose a folder to get started.'),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.icon(
                onPressed: app.importFiles,
                icon: const Icon(Icons.audio_file_rounded),
                label: const Text('Choose files'),
              ),
              OutlinedButton.icon(
                onPressed: app.importFolder,
                icon: const Icon(Icons.folder_open_rounded),
                label: const Text('Choose folder'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _trackList(
    List<Track> tracks, {
    bool canAdd = true,
    bool embedded = false,
    String? playlistId,
  }) {
    if (tracks.isEmpty) {
      return Center(
        child: Text(
          _query.isEmpty ? 'No music here yet.' : 'No matching tracks.',
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${tracks.length} tracks',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              TextButton.icon(
                onPressed: () => app.playAll(tracks),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Play all'),
              ),
            ],
          ),
        ),
        (embedded
            ? ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: tracks.length,
                itemBuilder: (context, index) {
                  return _trackTile(
                    context,
                    tracks[index],
                    tracks,
                    canAdd,
                    playlistId: playlistId,
                  );
                },
              )
            : Expanded(
                child: ListView.builder(
                  itemCount: tracks.length,
                  itemBuilder: (context, index) {
                    final track = tracks[index];
                    return _trackTile(
                      context,
                      track,
                      tracks,
                      canAdd,
                      playlistId: playlistId,
                    );
                  },
                ),
              )),
      ],
    );
  }

  Widget _trackTile(
    BuildContext context,
    Track track,
    List<Track> tracks,
    bool canAdd, {
    String? playlistId,
  }) => ListTile(
    leading: _Artwork(path: track.artworkPath),
    title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Text(
      '${track.artist}  ·  ${track.album}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    onTap: () => app.play(track, source: tracks),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_duration(track.duration)),
        IconButton(
          tooltip: track.favorite ? 'Remove favorite' : 'Add to favorites',
          onPressed: () => app.toggleFavorite(track),
          icon: Icon(track.favorite ? Icons.favorite : Icons.favorite_border),
        ),
        PopupMenuButton<String>(
          onSelected: (action) {
            if (action == 'next') {
              app.playback.insertQueueItem(
                (app.playback.currentTrackIndex ?? 0) + 1,
                app.mediaItem(track),
              );
            }
            if (action == 'queue') {
              app.playback.addQueueItem(app.mediaItem(track));
            }
            if (action == 'playlist') {
              _choosePlaylist(track);
            }
            if (action == 'remove' && playlistId != null) {
              app.removeFromPlaylist(playlistId, track).then((_) {
                if (mounted) setState(() {});
              });
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'next', child: Text('Play next')),
            const PopupMenuItem(value: 'queue', child: Text('Add to queue')),
            if (canAdd && app.playlists.isNotEmpty)
              const PopupMenuItem(
                value: 'playlist',
                child: Text('Add to playlist'),
              ),
            if (playlistId != null)
              const PopupMenuItem(
                value: 'remove',
                child: Text('Remove from playlist'),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _playlistsView() => Column(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: Row(
          children: [
            Text('${app.playlists.length} playlists'),
            const Spacer(),
            FilledButton.tonalIcon(
              onPressed: _createPlaylist,
              icon: const Icon(Icons.add_rounded),
              label: const Text('New playlist'),
            ),
          ],
        ),
      ),
      Expanded(
        child: app.playlists.isEmpty
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.queue_music_rounded, size: 44),
                    const SizedBox(height: 10),
                    const Text(
                      'Create a playlist for a mood, a moment, or a long drive.',
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _createPlaylist,
                      child: const Text('Create playlist'),
                    ),
                  ],
                ),
              )
            : ListView(
                children: [
                  for (final playlist in app.playlists)
                    ListTile(
                      leading: const _Artwork(icon: Icons.queue_music_rounded),
                      title: Text(playlist['name']! as String),
                      subtitle: const Text('Open playlist'),
                      onTap: () => setState(() {
                        _selectedPlaylist = playlist['id']! as String;
                      }),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) {
                          final id = playlist['id']! as String;
                          if (action == 'rename') _renamePlaylist(playlist);
                          if (action == 'delete') _deletePlaylist(id);
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'rename', child: Text('Rename')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    ],
  );

  void _createPlaylist() {
    final input = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New playlist'),
        content: TextField(
          controller: input,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Playlist name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              app.createPlaylist(input.text);
              Navigator.pop(context);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _renamePlaylist(Map<String, Object?> playlist) {
    final input = TextEditingController(text: playlist['name']! as String);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename playlist'),
        content: TextField(
          controller: input,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Playlist name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              app.renamePlaylist(playlist['id']! as String, input.text);
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _deletePlaylist(String playlistId) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete playlist?'),
        content: const Text(
          'The playlist will be removed. Your music files stay untouched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              app.deletePlaylist(playlistId);
              if (_selectedPlaylist == playlistId) {
                setState(() => _selectedPlaylist = null);
              }
              Navigator.pop(context);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _choosePlaylist(Track track) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Add to playlist')),
            for (final playlist in app.playlists)
              ListTile(
                title: Text(playlist['name']! as String),
                onTap: () {
                  app.addToPlaylist(playlist['id']! as String, track);
                  Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showAppearance() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => StatefulBuilder(
      builder: (context, setSheetState) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .78,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 4),
                child: Text(
                  'Make it yours',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
                child: Text(
                  'Choose a complete color world for your music.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
                  itemCount: ThemePreset.values.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final preset = ThemePreset.values[index];
                    final selected = app.themePreset == preset;
                    return _ThemePreviewCard(
                      preset: preset,
                      selected: selected,
                      onTap: () async {
                        await app.setTheme(preset);
                        setSheetState(() {});
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  void _showQueue() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .65,
        child: Column(
          children: [
            const ListTile(title: Text('Up next')),
            Expanded(
              child: StreamBuilder<List<MediaItem>>(
                stream: app.playback.queue,
                initialData: app.playback.queue.value,
                builder: (context, snapshot) => ReorderableListView.builder(
                  itemCount: snapshot.data?.length ?? 0,
                  onReorder: app.playback.reorderQueue,
                  itemBuilder: (context, index) {
                    final item = snapshot.data![index];
                    return ListTile(
                      key: ValueKey(item.id),
                      leading: const _Artwork(),
                      title: Text(item.title),
                      subtitle: Text(item.artist ?? ''),
                      onTap: () => app.playback.skipToQueueItem(index),
                      trailing: IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => app.playback.removeQueueItemAt(index),
                      ),
                    );
                  },
                ),
              ),
            ),
            TextButton(
              onPressed: app.playback.clearQueue,
              child: const Text('Clear queue'),
            ),
          ],
        ),
      ),
    ),
  );

  void _showNowPlaying() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _NowPlayingScreen(app: app, onQueue: _showQueue),
  );
}

class _Artwork extends StatelessWidget {
  const _Artwork({this.icon = Icons.album_rounded, this.path});
  final IconData icon;
  final String? path;
  @override
  Widget build(BuildContext context) {
    final fallback = Theme.of(context).colorScheme.surfaceContainerHighest;
    if (path != null && File(path!).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(
          File(path!),
          width: 46,
          height: 46,
          fit: BoxFit.cover,
          cacheWidth: 128,
          errorBuilder: (_, _, _) => _placeholder(fallback, context),
        ),
      );
    }
    return _placeholder(fallback, context);
  }

  Widget _placeholder(Color color, BuildContext context) => Container(
    width: 46,
    height: 46,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}

class _ThemePreviewCard extends StatelessWidget {
  const _ThemePreviewCard({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final ThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: preset.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? preset.accent
                : preset.mutedForeground.withValues(alpha: .22),
            width: selected ? 2 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: preset.accent.withValues(alpha: .12),
                    blurRadius: 18,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          preset.label,
                          style: TextStyle(
                            color: preset.foreground,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (selected)
                        Icon(Icons.check_circle_rounded, color: preset.accent),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    preset.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      height: 1.25,
                      fontSize: 12,
                      color: preset.mutedForeground,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    children:
                        [
                              preset.background,
                              preset.surface,
                              preset.raisedSurface,
                              preset.accent,
                              preset.secondaryAccent,
                            ]
                            .map(
                              (color) => Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: preset.mutedForeground.withValues(
                                      alpha: .25,
                                    ),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _ThemeMiniPreview(preset: preset),
          ],
        ),
      ),
    ),
  );
}

class _ThemeMiniPreview extends StatelessWidget {
  const _ThemeMiniPreview({required this.preset});
  final ThemePreset preset;

  @override
  Widget build(BuildContext context) => Container(
    width: 90,
    height: 78,
    padding: const EdgeInsets.all(7),
    decoration: BoxDecoration(
      color: preset.background,
      borderRadius: BorderRadius.circular(13),
    ),
    child: Column(
      children: [
        Row(
          children: [
            Container(
              width: 21,
              height: 21,
              decoration: BoxDecoration(
                color: preset.accent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(
                Icons.graphic_eq_rounded,
                size: 13,
                color: preset.background,
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Container(
                height: 5,
                decoration: BoxDecoration(
                  color: preset.foreground.withValues(alpha: .78),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ],
        ),
        const Spacer(),
        Row(
          children: [
            Expanded(
              child: Container(
                height: 22,
                decoration: BoxDecoration(
                  color: preset.raisedSurface,
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
            ),
            const SizedBox(width: 5),
            Icon(
              Icons.play_circle_fill_rounded,
              color: preset.accent,
              size: 24,
            ),
          ],
        ),
      ],
    ),
  );
}

class _NowPlayingBar extends StatelessWidget {
  const _NowPlayingBar({
    required this.app,
    required this.onOpenQueue,
    required this.onOpenPlayer,
  });
  final AppController app;
  final VoidCallback onOpenQueue;
  final VoidCallback onOpenPlayer;

  @override
  Widget build(BuildContext context) => StreamBuilder<MediaItem?>(
    stream: app.playback.mediaItem,
    initialData: app.playback.mediaItem.value,
    builder: (context, mediaSnapshot) {
      final item = mediaSnapshot.data;
      if (item == null) return const SizedBox(height: 8);
      return Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StreamBuilder<Duration>(
                stream: app.playback.player.positionStream,
                initialData: Duration.zero,
                builder: (context, positionSnapshot) {
                  final duration =
                      app.playback.player.duration ??
                      item.duration ??
                      Duration.zero;
                  final max = duration.inMilliseconds
                      .toDouble()
                      .clamp(1, double.infinity)
                      .toDouble();
                  final value = positionSnapshot.data!.inMilliseconds
                      .toDouble()
                      .clamp(0, max)
                      .toDouble();
                  return Slider(
                    value: value,
                    max: max,
                    onChanged: (v) =>
                        app.playback.seek(Duration(milliseconds: v.round())),
                  );
                },
              ),
              Row(
                children: [
                  _Artwork(path: item.artUri?.toFilePath()),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: onOpenPlayer,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            item.artist ?? 'Unknown artist',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Previous',
                    onPressed: app.playback.skipToPrevious,
                    icon: const Icon(Icons.skip_previous_rounded),
                  ),
                  StreamBuilder<PlaybackState>(
                    stream: app.playback.playbackState,
                    initialData: app.playback.playbackState.value,
                    builder: (context, snapshot) => IconButton.filledTonal(
                      tooltip: snapshot.data!.playing ? 'Pause' : 'Play',
                      onPressed: snapshot.data!.playing
                          ? app.playback.pause
                          : app.playback.play,
                      icon: Icon(
                        snapshot.data!.playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next',
                    onPressed: app.playback.skipToNext,
                    icon: const Icon(Icons.skip_next_rounded),
                  ),
                  IconButton(
                    tooltip: 'Queue',
                    onPressed: onOpenQueue,
                    icon: const Icon(Icons.queue_music_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _NowPlayingScreen extends StatelessWidget {
  const _NowPlayingScreen({required this.app, required this.onQueue});
  final AppController app;
  final VoidCallback onQueue;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .88,
      child: StreamBuilder<MediaItem?>(
        stream: app.playback.mediaItem,
        initialData: app.playback.mediaItem.value,
        builder: (context, itemSnapshot) {
          final item = itemSnapshot.data;
          if (item == null) return const Center(child: Text('Nothing playing'));
          return Padding(
            padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                    ),
                    const Expanded(
                      child: Text('NOW PLAYING', textAlign: TextAlign.center),
                    ),
                    IconButton(
                      onPressed: onQueue,
                      icon: const Icon(Icons.queue_music_rounded),
                    ),
                  ],
                ),
                const Spacer(),
                AspectRatio(
                  aspectRatio: 1,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: item.artUri == null
                        ? ColoredBox(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            child: Icon(
                              Icons.album_rounded,
                              size: 88,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          )
                        : Image.file(
                            File(item.artUri!.toFilePath()),
                            fit: BoxFit.cover,
                            cacheWidth: 900,
                            errorBuilder: (_, _, _) => ColoredBox(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              child: const Icon(Icons.album_rounded, size: 88),
                            ),
                          ),
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${item.artist ?? 'Unknown artist'}  ·  ${item.album ?? 'Unknown album'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        final track = app.tracks
                            .where((track) => track.id == item.id)
                            .firstOrNull;
                        if (track != null) app.toggleFavorite(track);
                      },
                      icon: const Icon(Icons.favorite_border_rounded),
                    ),
                  ],
                ),
                StreamBuilder<Duration>(
                  stream: app.playback.player.positionStream,
                  initialData: Duration.zero,
                  builder: (context, positionSnapshot) {
                    final duration =
                        app.playback.player.duration ??
                        item.duration ??
                        Duration.zero;
                    final max = duration.inMilliseconds
                        .toDouble()
                        .clamp(1, double.infinity)
                        .toDouble();
                    final position = positionSnapshot.data ?? Duration.zero;
                    final value = position.inMilliseconds
                        .toDouble()
                        .clamp(0, max)
                        .toDouble();
                    return Column(
                      children: [
                        Slider(
                          value: value,
                          max: max,
                          onChanged: (value) => app.playback.seek(
                            Duration(milliseconds: value.round()),
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(_duration(position)),
                            Text(_duration(duration)),
                          ],
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 8),
                StreamBuilder<PlaybackState>(
                  stream: app.playback.playbackState,
                  initialData: app.playback.playbackState.value,
                  builder: (context, snapshot) {
                    final state = snapshot.data!;
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          tooltip: 'Shuffle',
                          onPressed: () => app.playback.setShuffleMode(
                            state.shuffleMode == AudioServiceShuffleMode.none
                                ? AudioServiceShuffleMode.all
                                : AudioServiceShuffleMode.none,
                          ),
                          color:
                              state.shuffleMode == AudioServiceShuffleMode.none
                              ? null
                              : Theme.of(context).colorScheme.primary,
                          icon: const Icon(Icons.shuffle_rounded),
                        ),
                        IconButton(
                          onPressed: app.playback.skipToPrevious,
                          icon: const Icon(
                            Icons.skip_previous_rounded,
                            size: 38,
                          ),
                        ),
                        IconButton.filled(
                          onPressed: state.playing
                              ? app.playback.pause
                              : app.playback.play,
                          iconSize: 34,
                          icon: Icon(
                            state.playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                        ),
                        IconButton(
                          onPressed: app.playback.skipToNext,
                          icon: const Icon(Icons.skip_next_rounded, size: 38),
                        ),
                        IconButton(
                          tooltip: 'Repeat',
                          onPressed: () {
                            final next = switch (state.repeatMode) {
                              AudioServiceRepeatMode.none =>
                                AudioServiceRepeatMode.all,
                              AudioServiceRepeatMode.all =>
                                AudioServiceRepeatMode.one,
                              _ => AudioServiceRepeatMode.none,
                            };
                            app.playback.setRepeatMode(next);
                          },
                          color: state.repeatMode == AudioServiceRepeatMode.none
                              ? null
                              : Theme.of(context).colorScheme.primary,
                          icon: Icon(
                            state.repeatMode == AudioServiceRepeatMode.one
                                ? Icons.repeat_one_rounded
                                : Icons.repeat_rounded,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

String _duration(Duration duration) {
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '${duration.inHours > 0 ? '${duration.inHours}:' : ''}$minutes:$seconds';
}

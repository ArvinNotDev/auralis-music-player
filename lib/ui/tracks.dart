import 'package:audio_service/audio_service.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/track.dart';
import 'components.dart';

String tracksCount(BuildContext context, int count) =>
    context.count(count, count == 1 ? 'track' : 'tracks');

class TrackRow extends StatelessWidget {
  const TrackRow({
    required this.app,
    required this.track,
    required this.source,
    this.playlistId,
    this.showAlbum = false,
    this.selectionMode = false,
    this.isSelected = false,
    this.onSelectionTap,
    this.onSelectionStart,
    this.listenToPlayback = true,
    this.currentTrackId,
    this.currentTrackPlaying = false,
    super.key,
  });
  final AppController app;
  final Track track;
  final List<Track> source;
  final String? playlistId;
  final bool showAlbum;
  final bool selectionMode;
  final bool isSelected;
  final ValueChanged<Track>? onSelectionTap;
  final ValueChanged<Track>? onSelectionStart;
  final bool listenToPlayback;
  final String? currentTrackId;
  final bool currentTrackPlaying;

  @override
  Widget build(BuildContext context) {
    if (!listenToPlayback) {
      final active = track.id == currentTrackId;
      return _tile(context, active, active && currentTrackPlaying);
    }

    return StreamBuilder<bool>(
      key: ValueKey((app, track.id)),
      stream: app.playback.mediaItem
          .map((item) => item?.id == track.id)
          .distinct(),
      initialData: app.playback.mediaItem.value?.id == track.id,
      builder: (context, snapshot) {
        if (snapshot.data != true) return _tile(context, false, false);
        return StreamBuilder<bool>(
          stream: app.playback.player.playingStream,
          initialData: app.playback.player.playing,
          builder: (context, playing) =>
              _tile(context, true, playing.data == true),
        );
      },
    );
  }

  Widget _tile(BuildContext context, bool active, bool isPlaying) {
      return Material(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(17),
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
          splashColor: Colors.transparent,
          onLongPress: onSelectionStart == null
              ? () => trackMenu(context, app, track, playlistId: playlistId)
              : () => onSelectionStart!(track),
          contentPadding: const EdgeInsetsDirectional.only(start: 8, end: 0),
          minLeadingWidth: 0,
          horizontalTitleGap: 10,
          selected: selectionMode ? isSelected : active,
          selectedTileColor: context.colors.primary.withValues(
            alpha: selectionMode ? .16 : .11,
          ),
          leading: SizedBox.square(
            dimension: 44,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Artwork(path: track.artworkPath, decodeSize: 144),
                if (isPlaying && !selectionMode)
                  PositionedDirectional(
                    end: 3,
                    bottom: 3,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .62),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: NowPlayingEqualizer(
                          height: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                if (selectionMode)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: isSelected
                            ? context.colors.primary.withValues(alpha: .88)
                            : Colors.black.withValues(alpha: .30),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Icon(
                          isSelected
                              ? Icons.check_rounded
                              : Icons.circle_outlined,
                          color: Colors.white,
                          size: 23,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          title: Text(
            track.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.type.titleMedium?.copyWith(
              color: active ? context.colors.primary : !track.available ? context.colors.onSurfaceVariant : null,
              fontWeight: active ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
          subtitle: Text(
            !track.available
                ? '${context.artist(track.artist)} · ${context.t('File not on this device')}'
                : showAlbum
                ? '${context.artist(track.artist)} · ${context.album(track.album)}'
                : context.artist(track.artist),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.muted,
          ),
          onTap: selectionMode
              ? () => onSelectionTap?.call(track)
              : () => track.available
                  ? attempt(
                      context,
                      () => app.play(track, source: source),
                      error: playbackError,
                    )
                  : feedback(context, context.t('File not on this device')),
          trailing: selectionMode
              ? const SizedBox(width: 12)
              : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (track.favorite)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 5),
                  child: Icon(
                    Icons.favorite_rounded,
                    size: 13,
                    color: context.colors.primary,
                    semanticLabel: context.t('Favorites'),
                  ),
                ),
              if (MediaQuery.sizeOf(context).width >= 320 &&
                  MediaQuery.textScalerOf(context).scale(12) < 19)
                Text(
                  context.time(track.duration),
                  textDirection: TextDirection.ltr,
                  style: context.type.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              LiquidIcon(
                tooltip: context.t('More options'),
                onPressed: () =>
                    trackMenu(context, app, track, playlistId: playlistId),
                icon: Icon(
                  track.available
                      ? Icons.more_horiz_rounded
                      : Icons.cloud_off_rounded,
                ),
              ),
            ],
          ),
        ),
      );
  }
}

SliverList songSliver(
  AppController app,
  List<Track> tracks, {
  String? playlistId,
  bool showAlbum = false,
  Set<String>? selectedTrackIds,
  ValueChanged<Track>? onSelectionTap,
  ValueChanged<Track>? onSelectionStart,
  int? itemCount,
  bool listenToPlayback = true,
  String? currentTrackId,
  bool currentTrackPlaying = false,
}) => SliverList(
  delegate: SliverChildBuilderDelegate(
    (context, index) {
      final track = tracks[index];
      return Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: TrackRow(
          key: ValueKey(track.id),
          app: app,
          track: track,
          source: tracks,
          playlistId: playlistId,
          showAlbum: showAlbum,
          selectionMode: selectedTrackIds?.isNotEmpty == true,
          isSelected: selectedTrackIds?.contains(track.id) == true,
          onSelectionTap: onSelectionTap == null
              ? null
              : (_) => onSelectionTap(track),
          onSelectionStart: onSelectionStart == null
              ? null
              : (_) => onSelectionStart(track),
          listenToPlayback: listenToPlayback,
          currentTrackId: currentTrackId,
          currentTrackPlaying: currentTrackPlaying,
        ),
      );
    },
    childCount: (itemCount ?? tracks.length)
        .clamp(0, tracks.length)
        .toInt(),
    addAutomaticKeepAlives: false,
  ),
);

enum _TrackAction { favorite, next, queue, playlist, remove }

Future<void> trackMenu(
  BuildContext context,
  AppController app,
  Track track, {
  String? playlistId,
}) async {
  final favorite = app.favorites.any((item) => item.id == track.id);
  final choice = await options(context, track.title, [
    if (track.available)
      (
        value: _TrackAction.favorite,
        label: context.t(favorite ? 'Remove favorite' : 'Add to favorites'),
        icon: favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        selected: false,
      ),
    if (track.available)
      (
        value: _TrackAction.next,
        label: context.t('Play next'),
        icon: Icons.playlist_play_rounded,
        selected: false,
      ),
    if (track.available)
      (
        value: _TrackAction.queue,
        label: context.t('Add to queue'),
        icon: Icons.queue_music_rounded,
        selected: false,
      ),
    if (track.available)
      (
        value: _TrackAction.playlist,
        label: context.t('Add to playlist'),
        icon: Icons.playlist_add_rounded,
        selected: false,
      ),
    if (playlistId != null)
      (
        value: _TrackAction.remove,
        label: context.t('Remove from playlist'),
        icon: Icons.remove_circle_outline_rounded,
        selected: false,
      ),
  ]);
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case _TrackAction.favorite:
      final current = app.tracks
          .where((song) => song.id == track.id)
          .firstOrNull;
      if (current != null) {
        await attempt(context, () => app.toggleFavorite(current));
      }
    case _TrackAction.next:
      if (app.playback.playbackState.value.shuffleMode !=
          AudioServiceShuffleMode.none) {
        feedback(
          context,
          context.t(
            'Turn off shuffle to place a track directly after this one.',
          ),
        );
        return;
      }
      await attempt(context, () async {
        await app.playback.insertQueueItem(
          (app.playback.currentTrackIndex ?? -1) + 1,
          app.mediaItem(track),
        );
        if (context.mounted) {
          feedback(context, context.t('Queued to play next'));
        }
      }, error: playbackError);
    case _TrackAction.queue:
      await attempt(context, () async {
        await app.playback.addQueueItem(app.mediaItem(track));
        if (context.mounted) feedback(context, context.t('Added to queue'));
      }, error: playbackError);
    case _TrackAction.playlist:
      await choosePlaylist(context, app, track);
    case _TrackAction.remove:
      if (playlistId != null) {
        await attempt(context, () => app.removeFromPlaylist(playlistId, track));
      }
  }
}

Future<void> choosePlaylist(
  BuildContext context,
  AppController app,
  Track track,
) async {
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
  if (!context.mounted || id == null) return;
  if (id.isEmpty) {
    final name = await playlistName(context);
    if (!context.mounted || name == null) return;
    await attempt(context, () async {
      final created = await app.createPlaylist(name);
      if (created == null) return;
      await app.addToPlaylist(created, track);
      if (context.mounted) feedback(context, context.t('Added to playlist'));
    });
  } else {
    await attempt(context, () async {
      await app.addToPlaylist(id, track);
      if (context.mounted) feedback(context, context.t('Added to playlist'));
    });
  }
}

Future<String?> playlistName(BuildContext context, {String? initial}) =>
    showDialog<String>(
      context: context,
      useSafeArea: true,
      builder: (_) => _PlaylistNameDialog(initial: initial),
    );

class _PlaylistNameDialog extends StatefulWidget {
  const _PlaylistNameDialog({this.initial});
  final String? initial;
  @override
  State<_PlaylistNameDialog> createState() => _PlaylistNameDialogState();
}

class _PlaylistNameDialogState extends State<_PlaylistNameDialog> {
  late final TextEditingController _input;
  @override
  void initState() {
    super.initState();
    _input = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _save() {
    final name = _input.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final landscape = isLandscapePhoneLayout(context);
    final size = MediaQuery.sizeOf(context);
    return AlertDialog(
      scrollable: true,
      insetPadding: EdgeInsets.symmetric(
        horizontal: landscape
            ? (size.width * .20).clamp(32.0, 120.0).toDouble()
            : 40,
        vertical: landscape ? 12 : 24,
      ),
      title: Text(
        context.t(widget.initial == null ? 'New playlist' : 'Rename playlist'),
      ),
      content: TextField(
        controller: _input,
        autofocus: true,
        maxLength: 90,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(labelText: context.t('Playlist name')),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.t('Cancel')),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _input,
          builder: (context, value, _) => FilledButton(
            onPressed: value.text.trim().isEmpty ? null : _save,
            child: Text(context.t(widget.initial == null ? 'Create' : 'Save')),
          ),
        ),
      ],
    );
  }
}

Widget playButtons(
  BuildContext context,
  AppController app,
  List<Track> tracks, {
  bool compact = false,
}) => compact
    ? Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LiquidIcon(
            tooltip: context.t('Play all'),
            onPressed: tracks.isEmpty
                ? null
                : () => attempt(context, () async {
                    await app.playback.setShuffleMode(
                      AudioServiceShuffleMode.none,
                    );
                    await app.playAll(tracks);
                  }, error: playbackError),
            icon: const Icon(Icons.play_arrow_rounded),
            size: 48,
          ),
          const SizedBox(width: 4),
          LiquidIcon(
            tooltip: context.t('Shuffle'),
            onPressed: tracks.isEmpty
                ? null
                : () => attempt(context, () async {
                    final shuffled = [...tracks]..shuffle();
                    await app.playback.setShuffleMode(
                      AudioServiceShuffleMode.all,
                    );
                    await app.playAll(shuffled);
                  }, error: playbackError),
            icon: const Icon(Icons.shuffle_rounded),
            size: 48,
          ),
        ],
      )
    : Wrap(
        alignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 4,
        children: [
          LiquidAction.icon(
            onPressed: tracks.isEmpty
                ? null
                : () => attempt(context, () async {
                    await app.playback.setShuffleMode(
                      AudioServiceShuffleMode.none,
                    );
                    await app.playAll(tracks);
                  }, error: playbackError),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(context.t('Play all'), textAlign: TextAlign.center),
          ),
          LiquidAction.icon(
            secondary: true,
            onPressed: tracks.isEmpty
                ? null
                : () => attempt(context, () async {
                    final shuffled = [...tracks]..shuffle();
                    await app.playback.setShuffleMode(
                      AudioServiceShuffleMode.all,
                    );
                    await app.playAll(shuffled);
                  }, error: playbackError),
            icon: const Icon(Icons.shuffle_rounded),
            label: Text(context.t('Shuffle'), textAlign: TextAlign.center),
          ),
        ],
      );

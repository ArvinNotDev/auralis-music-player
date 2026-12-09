// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/auralis_theme.dart';
import 'library_store.dart';
import 'playback_handler.dart';
import 'track.dart';

class AppController extends ChangeNotifier {
  AppController(this.library, this.playback, this.preferences) {
    var initialQueueEvent = true;
    playback.queue.listen((items) {
      if (initialQueueEvent) {
        initialQueueEvent = false;
        return;
      }
      preferences.setStringList(
        'last_queue',
        items.map((item) => item.id).toList(),
      );
    });
  }

  final LibraryStore library;
  final AuralisPlaybackHandler playback;
  final SharedPreferences preferences;
  List<Track> tracks = const [];
  List<Track> favorites = const [];
  List<Map<String, Object?>> playlists = const [];
  bool importing = false;
  String? importError;
  ThemePreset get themePreset => readThemePreset(preferences);

  static ThemePreset readThemePreset(SharedPreferences preferences) {
    final index = (preferences.getInt('theme_preset') ?? 0).clamp(
      0,
      ThemePreset.values.length - 1,
    );
    return ThemePreset.values[index];
  }

  Future<void> load() async {
    tracks = await library.tracks();
    favorites = await library.favorites();
    playlists = await library.playlists();
    notifyListeners();
  }

  Future<void> restoreQueue() async {
    final ids = preferences.getStringList('last_queue') ?? const <String>[];
    if (ids.isEmpty || tracks.isEmpty) return;
    final byId = {for (final track in tracks) track.id: track};
    final restored = ids.map((id) => byId[id]).whereType<Track>().toList();
    await playback.restoreQueue(restored);
  }

  Future<void> importFiles() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'mp3',
        'flac',
        'wav',
        'm4a',
        'aac',
        'ogg',
        'opus',
        'wma',
      ],
      allowMultiple: true,
    );
    if (result == null) return;
    await _importPaths(
      result.files.map((file) => file.path).whereType<String>(),
    );
  }

  Future<void> importFolder() async {
    final folder = await FilePicker.getDirectoryPath();
    if (folder == null) return;
    importing = true;
    importError = null;
    notifyListeners();
    try {
      final paths = <String>[];
      await for (final entity in Directory(
        folder,
      ).list(recursive: true, followLinks: false)) {
        if (entity is File) paths.add(entity.path);
      }
      await _importPaths(paths, alreadyLoading: true);
    } on Object catch (error) {
      importError = 'Could not scan this folder: $error';
    } finally {
      importing = false;
      await load();
    }
  }

  Future<void> _importPaths(
    Iterable<String> paths, {
    bool alreadyLoading = false,
  }) async {
    if (!alreadyLoading) {
      importing = true;
      importError = null;
      notifyListeners();
    }
    try {
      await library.importPaths(paths);
    } on Object catch (error) {
      importError = 'Music could not be imported: $error';
    } finally {
      if (!alreadyLoading) importing = false;
      await load();
    }
  }

  Future<void> setTheme(ThemePreset preset) async {
    await preferences.setInt('theme_preset', preset.index);
    notifyListeners();
  }

  Future<void> toggleFavorite(Track track) async {
    await library.setFavorite(track, !track.favorite);
    await load();
  }

  Future<void> createPlaylist(String name) async {
    if (name.trim().isEmpty) return;
    await library.createPlaylist(
      DateTime.now().microsecondsSinceEpoch.toString(),
      name,
    );
    await load();
  }

  Future<void> renamePlaylist(String playlistId, String name) async {
    if (name.trim().isEmpty) return;
    await library.renamePlaylist(playlistId, name);
    await load();
  }

  Future<void> deletePlaylist(String playlistId) async {
    await library.deletePlaylist(playlistId);
    await load();
  }

  Future<void> addToPlaylist(String playlistId, Track track) async {
    await library.addToPlaylist(playlistId, track);
  }

  Future<void> removeFromPlaylist(String playlistId, Track track) async {
    await library.removeFromPlaylist(playlistId, track.id);
  }

  Future<void> play(Track track, {List<Track>? source}) async {
    final list = source ?? tracks;
    await playback.playTrack(track, list);
    await library.recordPlay(track);
  }

  Future<void> playAll(List<Track> list) async {
    await playback.playTracks(list);
    final current = list.firstOrNull;
    if (current != null) await library.recordPlay(current);
  }

  MediaItem mediaItem(Track track) => MediaItem(
    id: track.id,
    title: track.title,
    artist: track.artist,
    album: track.album,
    duration: track.duration,
    artUri: track.artworkPath == null ? null : Uri.file(track.artworkPath!),
    extras: {'path': track.path},
  );

  Future<void> disposeAsync() async {
    await playback.dispose();
    await library.dispose();
  }
}

Future<AppController> initializeApp() async {
  final library = await LibraryStore.open();
  final preferences = await SharedPreferences.getInstance();
  await migrateThemePreference(preferences);
  final handler = await AudioService.init(
    builder: AuralisPlaybackHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'dev.auralis.music.playback',
      androidNotificationChannelName: 'Auralis playback',
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: false,
    ),
  );
  final playback = handler;
  final controller = AppController(library, playback, preferences);
  await playback.initAudioSession();
  await controller.load();
  await controller.restoreQueue();
  return controller;
}

Future<void> migrateThemePreference(SharedPreferences preferences) async {
  final stored = preferences.getInt('theme_preset');
  if (stored == null) {
    // Existing mode 1 was light; map it to Porcelain. System and dark safely
    // land on Obsidian, the default dark Auralis theme.
    final legacyMode = preferences.getInt('theme_mode');
    final migrated = legacyMode == 1
        ? ThemePreset.porcelain.index
        : ThemePreset.obsidian.index;
    await preferences.setInt('theme_preset', migrated);
  } else {
    await preferences.setInt(
      'theme_preset',
      stored.clamp(0, ThemePreset.values.length - 1),
    );
  }
  await preferences.remove('theme_mode');
}

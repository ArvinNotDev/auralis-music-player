// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/auralis_theme.dart';
import 'device_discovery.dart';
import 'library_store.dart';
import 'playback_handler.dart';
import 'track.dart';

class AppController extends ChangeNotifier {
  AppController(this.library, this.playback, this.preferences) {
    var initialQueueEvent = true;
    _queueSubscription = playback.queue.listen((items) {
      if (initialQueueEvent) {
        initialQueueEvent = false;
        return;
      }
      preferences.setStringList(
        'last_queue',
        items.map((item) => item.id).toList(),
      );
    });
    _playSubscription = playback.playbackState.listen(_observePlayback);
  }

  late final StreamSubscription<List<MediaItem>> _queueSubscription;
  late final StreamSubscription<PlaybackState> _playSubscription;
  String? _lastSessionTrack;
  bool _disposed = false;

  List<String> get recentIds =>
      preferences.getStringList('recent_track_ids') ?? const [];

  void _observePlayback(PlaybackState state) {
    if (!state.playing || state.processingState != AudioProcessingState.ready) {
      if (state.processingState == AudioProcessingState.completed ||
          state.processingState == AudioProcessingState.idle) {
        _lastSessionTrack = null;
      }
      return;
    }
    final index = state.queueIndex;
    final queue = playback.currentQueue;
    if (index == null || index < 0 || index >= queue.length) return;
    final track = queue[index];
    if (track.id == _lastSessionTrack) return;
    _lastSessionTrack = track.id;
    unawaited(_recordPlay(track));
  }

  Future<void> _recordPlay(Track track) async {
    try {
      await preferences.setStringList('recent_track_ids', [
        track.id,
        ...recentIds.where((id) => id != track.id).take(39),
      ]);
      await library.recordPlay(track);
      final refreshed = await library.tracks();
      if (!_disposed) {
        tracks = refreshed;
        notifyListeners();
      }
    } on Exception {
      // A history write failure must not interrupt playback.
    }
  }

  late final discovery = DeviceDiscovery(
    library,
    preferences,
    load,
    canScan: () => !importing,
  );
  bool get glassEffects => preferences.getBool('glass_effects') ?? true;

  Future<void> setGlassEffects(bool enabled) async {
    await preferences.setBool('glass_effects', enabled);
    notifyListeners();
  }

  final LibraryStore library;
  final AuralisPlaybackHandler playback;
  final SharedPreferences preferences;
  List<Track> tracks = const [];
  List<Track> favorites = const [];
  List<Map<String, Object?>> playlists = const [];
  Map<String, List<Track>> playlistTracks = const {};
  bool importing = false;
  String? importError;
  bool? get preferPersian => preferences.getBool('language_fa');

  Future<void> setLanguage(bool? persian) async {
    if (persian == null) {
      await preferences.remove('language_fa');
    } else {
      await preferences.setBool('language_fa', persian);
    }
    notifyListeners();
  }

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
    playlistTracks = await library.playlistPreviews();
    notifyListeners();
  }

  Future<void> restoreQueue() async {
    final ids = preferences.getStringList('last_queue') ?? const <String>[];
    if (ids.isEmpty || tracks.isEmpty) return;
    final byId = {for (final track in tracks) track.id: track};
    final restored = ids.map((id) => byId[id]).whereType<Track>().toList();
    await playback.restoreQueue(restored);
  }

  Future<int?> importFiles() async {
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
    if (result == null) return null;
    return _importPaths(
      result.files.map((file) => file.path).whereType<String>(),
    );
  }

  Future<int?> importFolder() async {
    final folder = await FilePicker.getDirectoryPath();
    if (folder == null) return null;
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
      return await _importPaths(paths, alreadyLoading: true);
    } on Object catch (error) {
      importError = error.toString();
      return null;
    } finally {
      importing = false;
      await load();
    }
  }

  Future<int?> _importPaths(
    Iterable<String> paths, {
    bool alreadyLoading = false,
  }) async {
    if (!alreadyLoading) {
      importing = true;
      importError = null;
      notifyListeners();
    }
    try {
      await discovery.idle;
      return await library.importPaths(paths);
    } on Object catch (error) {
      importError = error.toString();
      return null;
    } finally {
      if (!alreadyLoading) {
        importing = false;
        await load();
      }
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

  Future<String?> createPlaylist(String name) async {
    if (name.trim().isEmpty) return null;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    await library.createPlaylist(id, name);
    await load();
    return id;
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
    playlistTracks = await library.playlistPreviews();
    notifyListeners();
  }

  Future<void> removeFromPlaylist(String playlistId, Track track) async {
    await library.removeFromPlaylist(playlistId, track.id);
    playlistTracks = await library.playlistPreviews();
    notifyListeners();
  }

  Future<void> play(Track track, {List<Track>? source}) async {
    _lastSessionTrack = null;
    await playback.playTrack(track, source ?? tracks);
  }

  Future<void> playAll(List<Track> list) async {
    _lastSessionTrack = null;
    await playback.playTracks(list);
  }

  MediaItem mediaItem(Track track) => MediaItem(
    id: track.id,
    title: track.title,
    artist: track.artist,
    album: track.album,
    duration: track.duration,
    artUri: track.artworkPath == null ? null : Uri.file(track.artworkPath!),
    extras: {'path': track.playbackLocation},
  );

  Future<void> disposeAsync() async {
    _disposed = true;
    await discovery.close();
    await _playSubscription.cancel();
    await _queueSubscription.cancel();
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
  await controller.discovery.prepare();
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

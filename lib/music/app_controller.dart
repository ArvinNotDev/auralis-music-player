// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/graphic_mode.dart';
import '../app/auralis_theme.dart';
import 'device_discovery.dart';
import 'library_store.dart';
import 'playback_handler.dart';
import 'track.dart';

const MethodChannel _homeWidgetChannel = MethodChannel(
  'dev.auralis.auralis/widgets',
);

const String _pendingWidgetPlayPreferenceKey = 'widget_pending_play';

class AppController extends ChangeNotifier {
  AppController(this.library, this.playback, this.preferences) {
    _homeWidgetChannel.setMethodCallHandler((call) async {
      if (call.method != 'seekTo') return null;
      final arguments = call.arguments;
      if (arguments is! Map) return null;
      final rawPosition = arguments['positionMs'];
      if (rawPosition is! num ||
          !rawPosition.isFinite ||
          rawPosition < 0) {
        return null;
      }
      _pendingWidgetSeekMs = rawPosition.toInt();
      _applyPendingWidgetSeekIfReady();
      return null;
    });

    var initialQueueEvent = true;
    _queueSubscription = playback.queue.listen((items) {
      if (initialQueueEvent) {
        initialQueueEvent = false;
        return;
      }
      if (items.isEmpty) {
        unawaited(_clearSavedQueue());
      } else {
        unawaited(
          preferences.setStringList(
            'last_queue',
            items.map((item) => item.id).toList(),
          ),
        );
      }
    });
    _playSubscription = playback.playbackState.listen(_observePlayback);
  }

  late final StreamSubscription<List<MediaItem>> _queueSubscription;
  late final StreamSubscription<PlaybackState> _playSubscription;
  String? _listeningTrackId;
  int? _lastListeningPositionMs;
  DateTime? _lastListeningUpdateAt;
  int _sessionListenedMs = 0;
  int _sessionMilestones = 0;
  bool _sessionWasPlaying = false;
  bool _sessionHasStarted = false;
  bool _sessionCompleted = false;
  String? _lastSnapshotTrack;
  int? _lastSnapshotIndex;
  bool? _lastSnapshotPlaying;
  DateTime _lastSnapshotAt = DateTime.fromMillisecondsSinceEpoch(0);
  String? _lastWidgetTrackKey;
  bool? _lastWidgetPlaying;
  int? _lastWidgetPositionMs;
  int? _pendingWidgetSeekMs;
  DateTime _lastWidgetUpdateAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _disposed = false;
  int _loadRevision = 0;
  Timer? _playStatsNotifyTimer;

  void _schedulePlayStatsNotification() {
    if (_playStatsNotifyTimer != null) return;
    _playStatsNotifyTimer = Timer(const Duration(milliseconds: 220), () {
      _playStatsNotifyTimer = null;
      if (!_disposed) notifyListeners();
    });
  }

  List<String> get recentIds =>
      preferences.getStringList('recent_track_ids') ?? const [];

  void _observePlayback(PlaybackState state) {
    _persistPlaybackSnapshot(state);

    final index = state.queueIndex;
    final queue = playback.currentQueue;
    if (index == null || index < 0 || index >= queue.length) {
      _resetListeningSession();
      return;
    }

    final track = queue[index];
    final durationMs = track.durationMs;
    final rawPositionMs = state.updatePosition.inMilliseconds;
    final positionMs = durationMs > 0
        ? rawPositionMs.clamp(0, durationMs).toInt()
        : rawPositionMs.clamp(0, 1 << 30).toInt();
    final playing = state.playing &&
        state.processingState == AudioProcessingState.ready;

    if (_listeningTrackId != track.id || (_sessionCompleted && playing)) {
      _beginListeningSession(track, positionMs);
    }

    final now = DateTime.now();
    final previousPosition = _lastListeningPositionMs;
    final elapsedMs = _lastListeningUpdateAt == null
        ? 0
        : now.difference(_lastListeningUpdateAt!).inMilliseconds;

    if (durationMs > 0 &&
        playing &&
        _sessionWasPlaying &&
        previousPosition != null) {
      final delta = positionMs - previousPosition;
      final maxExpectedDelta = elapsedMs * 2 + 1500;
      if (delta > 0 && delta <= (maxExpectedDelta < 3000 ? 3000 : maxExpectedDelta)) {
        _sessionListenedMs += delta;
      } else if (delta < -1000 &&
          previousPosition >= durationMs * .8 &&
          positionMs <= durationMs * .2) {
        // A same-track repeat starts a fresh listening session.
        _sessionListenedMs = 0;
        _sessionMilestones = 0;
      }
    } else if (durationMs > 0 &&
        state.processingState == AudioProcessingState.completed &&
        _sessionWasPlaying &&
        previousPosition != null) {
      final remainingMs = durationMs - previousPosition;
      if (remainingMs > 0 && remainingMs <= 2500) {
        _sessionListenedMs += remainingMs;
      }
      if (_sessionListenedMs >= durationMs * .95) {
        _sessionListenedMs = durationMs;
      }
    }

    _lastListeningPositionMs = positionMs;
    _lastListeningUpdateAt = now;
    _sessionWasPlaying = playing;

    if (playing && !_sessionHasStarted) {
      _sessionHasStarted = true;
      _rememberRecentTrack(track);
    }

    if (durationMs <= 0) return;

    final milestones = <int>[
      (durationMs / 3).ceil(),
      (durationMs * 2 / 3).ceil(),
      durationMs,
    ];
    while (_sessionMilestones < milestones.length &&
        _sessionListenedMs >= milestones[_sessionMilestones]) {
      _sessionMilestones++;
      _recordListeningMilestone(track, counted: _sessionMilestones == 1);
    }
    if (state.processingState == AudioProcessingState.completed) {
      _sessionCompleted = true;
      _sessionWasPlaying = false;
    }
  }

  void _resetListeningSession() {
    _listeningTrackId = null;
    _lastListeningPositionMs = null;
    _lastListeningUpdateAt = null;
    _sessionListenedMs = 0;
    _sessionMilestones = 0;
    _sessionWasPlaying = false;
    _sessionHasStarted = false;
    _sessionCompleted = false;
  }

  void _beginListeningSession(Track track, int positionMs) {
    _listeningTrackId = track.id;
    _lastListeningPositionMs = positionMs;
    _lastListeningUpdateAt = DateTime.now();
    _sessionListenedMs = 0;
    _sessionMilestones = 0;
    _sessionWasPlaying = false;
    _sessionHasStarted = false;
    _sessionCompleted = false;
  }

  void _rememberRecentTrack(Track track) {
    unawaited(() async {
      try {
        await preferences.setStringList('recent_track_ids', [
          track.id,
          ...recentIds.where((id) => id != track.id).take(39),
        ]);
      } on Object {
        // Recent history is optional and must never interrupt playback.
      }
    }());
    _schedulePlayStatsNotification();
  }

  void _recordListeningMilestone(Track track, {required bool counted}) {
    Track update(Track item) => item.id == track.id
        ? item.copyWithListeningStats(
            item.playCount + (counted ? 1 : 0),
            item.playScore + .1,
          )
        : item;
    tracks = List<Track>.unmodifiable(tracks.map(update));
    favorites = List<Track>.unmodifiable(favorites.map(update));
    unawaited(library.recordListeningMilestone(track.id, counted: counted)
        .catchError((Object _) {
          // Keep playback running if the statistics write fails.
        }));
    _schedulePlayStatsNotification();
  }

  void _persistPlaybackSnapshot(PlaybackState state) {
    final index = state.queueIndex;
    final queue = playback.currentQueue;
    final Track? track = index == null || index < 0 || index >= queue.length
        ? null
        : queue[index];
    _publishWidgetSnapshot(track, state);
    if (track == null) return;
    _applyPendingWidgetSeekIfReady();
    final selectedIndex = index!;

    final now = DateTime.now();
    final trackChanged = track.id != _lastSnapshotTrack;
    final indexChanged = index != _lastSnapshotIndex;
    final paused = !state.playing && _lastSnapshotPlaying != false;
    final periodic =
        state.playing &&
        now.difference(_lastSnapshotAt) >= const Duration(seconds: 5);
    if (!trackChanged && !indexChanged && !paused && !periodic) return;
    _lastSnapshotTrack = track.id;
    _lastSnapshotIndex = selectedIndex;
    _lastSnapshotPlaying = state.playing;
    _lastSnapshotAt = now;
    unawaited(() async {
      try {
        await preferences.setString('last_track_id', track.id);
        await preferences.setInt('last_queue_index', selectedIndex);
        await preferences.setInt(
          'last_position_ms',
          state.updatePosition.inMilliseconds,
        );
      } on Object {
        // Playback continues if saving the resume point fails.
      }
    }());
  }

  void _publishWidgetSnapshot(Track? track, PlaybackState state) {
    final trackKey = track == null
        ? null
        : [
            track.id,
            track.title,
            track.artist,
            track.artworkPath ?? '',
            track.durationMs.toString(),
          ].join('|');
    final now = DateTime.now();
    final trackChanged = trackKey != _lastWidgetTrackKey;
    final playbackChanged = state.playing != _lastWidgetPlaying;
    final positionMs = state.updatePosition.inMilliseconds;
    final pausedSeek = track != null &&
        !state.playing &&
        positionMs != _lastWidgetPositionMs;
    final periodic =
        track != null &&
        state.playing &&
        now.difference(_lastWidgetUpdateAt) >= const Duration(seconds: 5);
    if (!trackChanged && !playbackChanged && !pausedSeek && !periodic) return;

    _lastWidgetTrackKey = trackKey;
    _lastWidgetPlaying = state.playing;
    _lastWidgetPositionMs = positionMs;
    _lastWidgetUpdateAt = now;
    unawaited(_writeWidgetSnapshot(track, state));
  }

  void _applyPendingWidgetSeekIfReady() {
    final requestedPositionMs = _pendingWidgetSeekMs;
    if (requestedPositionMs == null) return;

    final queue = playback.currentQueue;
    final index = playback.playbackState.value.queueIndex ??
        playback.currentTrackIndex;
    if (index == null || index < 0 || index >= queue.length) return;

    final track = queue[index];
    final targetPositionMs = track.durationMs > 0
        ? requestedPositionMs.clamp(0, track.durationMs).toInt()
        : requestedPositionMs;
    _pendingWidgetSeekMs = null;

    unawaited(() async {
      try {
        await playback.seekForTrack(
          track.id,
          Duration(milliseconds: targetPositionMs),
        );
        if (playback.mediaItem.value?.id != track.id) return;
        final state = playback.playbackState.value;
        await _writeWidgetSnapshot(
          track,
          state,
          positionMs: targetPositionMs,
        );
        _lastWidgetPositionMs = targetPositionMs;
        _lastWidgetUpdateAt = DateTime.now();
      } on Object {
        // A widget seek must not interrupt playback or the app lifecycle.
      }
    }());
  }

  Future<void> _writeWidgetSnapshot(
    Track? track,
    PlaybackState state, {
    int? positionMs,
  }) async {
    try {
      await _homeWidgetChannel.invokeMethod<void>('updatePlayback', {
        'title': track?.title ?? '',
        'artist': track?.artist ?? '',
        'artworkPath': track?.artworkPath ?? '',
        'durationMs': track?.durationMs ?? 0,
        'positionMs': positionMs ?? state.updatePosition.inMilliseconds,
        'isPlaying': state.playing,
      });
    } on Object {
      // The app remains usable when the Android home-widget bridge is unavailable.
    }
  }

  Future<void> _clearSavedQueue() async {
    await preferences.remove('last_queue');
    await preferences.remove('last_queue_index');
    // Keep the last track and its position as a resume checkpoint after Stop.
    _lastSnapshotTrack = null;
    _lastSnapshotIndex = null;
    _lastSnapshotPlaying = null;
  }

  late final discovery = DeviceDiscovery(
    library,
    preferences,
    load,
    canScan: () => !importing,
  );
  static const _graphicModeKey = 'graphic_mode';

  static GraphicMode readGraphicMode(SharedPreferences preferences) {
    final saved = preferences.getString(_graphicModeKey);
    if (saved != null) return GraphicMode.fromStorage(saved);
    return preferences.getBool('glass_effects') == false
        ? GraphicMode.lite
        : GraphicMode.medium;
  }

  static Future<void> persistGraphicMode(
    SharedPreferences preferences,
    GraphicMode mode,
  ) async {
    await preferences.setString(_graphicModeKey, mode.name);
    // Keep the previous toggle in sync for older builds and user settings.
    await preferences.setBool('glass_effects', mode != GraphicMode.lite);
  }

  GraphicMode get graphicMode => readGraphicMode(preferences);

  static const _customBackgroundKey = 'custom_background_image';
  String? get backgroundImagePath => preferences.getString(_customBackgroundKey);

  Future<void> setCustomBackground(String sourcePath) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException('The selected image is no longer available.', sourcePath);
    }
    final extension = p.extension(sourcePath).toLowerCase();
    if (!const {'.jpg', '.jpeg', '.png', '.webp'}.contains(extension)) {
      throw const FormatException('Choose a JPG, PNG, or WebP image.');
    }
    final length = await source.length();
    if (length == 0 || length > 25 * 1024 * 1024) {
      throw const FormatException('The selected image must be smaller than 25 MB.');
    }

    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'custom-background'));
    await directory.create(recursive: true);
    final target = File(
      p.join(
        directory.path,
        'wallpaper-${DateTime.now().microsecondsSinceEpoch}$extension',
      ),
    );
    final previous = backgroundImagePath;
    try {
      await source.copy(target.path);
      await preferences.setString(_customBackgroundKey, target.path);
      if (previous != null && previous != target.path) {
        final root = p.normalize(p.absolute(directory.path)) + p.separator;
        final oldPath = p.normalize(p.absolute(previous));
        if (oldPath.startsWith(root)) {
          final oldFile = File(oldPath);
          try {
            if (await oldFile.exists()) await oldFile.delete();
          } on FileSystemException {
            // A stale previous wallpaper must not invalidate the new selection.
          }
        }
      }
    } catch (_) {
      if (await target.exists()) await target.delete();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> clearCustomBackground() async {
    final previous = backgroundImagePath;
    await preferences.remove(_customBackgroundKey);
    notifyListeners();
    if (previous == null) return;
    final support = await getApplicationSupportDirectory();
    final root = p.normalize(
      p.absolute(p.join(support.path, 'custom-background')),
    ) + p.separator;
    final oldPath = p.normalize(p.absolute(previous));
    if (oldPath.startsWith(root)) {
      final oldFile = File(oldPath);
      try {
        if (await oldFile.exists()) await oldFile.delete();
      } on FileSystemException {
        // Removing the preference is enough to disable the wallpaper.
      }
    }
  }

  bool get equalizerEnabled =>
      preferences.getBool('audio_equalizer_enabled') ?? false;

  List<double> get equalizerGains =>
      (preferences.getStringList('audio_equalizer_gains') ?? const <String>[])
          .map(double.tryParse)
          .map((value) => value != null && value.isFinite ? value : 0.0)
          .toList(growable: false);

  Future<void> setEqualizerEnabled(bool enabled) async {
    await playback.setEqualizerEnabled(enabled);
    await preferences.setBool('audio_equalizer_enabled', enabled);
    notifyListeners();
  }

  Future<void> setEqualizerGains(List<double> gains) async {
    await Future.wait([
      playback.setEqualizerGains(gains),
      saveEqualizerGains(gains),
    ]);
  }

  Future<void> saveEqualizerGains(List<double> gains) =>
      preferences.setStringList(
        'audio_equalizer_gains',
        gains.map((gain) => gain.toString()).toList(growable: false),
      );

  Future<void> setGraphicMode(GraphicMode mode) async {
    await persistGraphicMode(preferences, mode);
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

  static const _customThemesKey = 'custom_theme_presets';
  static const _activeThemeKey = 'active_theme_id';

  ThemePreset get themePreset => readThemePreset(preferences);
  AuralisTheme get currentTheme => readCurrentTheme(preferences);
  List<AuralisTheme> get customThemes => readCustomThemes(preferences);

  static ThemePreset readThemePreset(SharedPreferences preferences) {
    final index = (preferences.getInt('theme_preset') ?? 0).clamp(
      0,
      ThemePreset.values.length - 1,
    );
    return ThemePreset.values[index];
  }

  static List<AuralisTheme> readCustomThemes(
    SharedPreferences preferences,
  ) {
    final raw = preferences.getString(_customThemesKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final result = <AuralisTheme>[];
      final seen = <String>{};
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final theme = AuralisTheme.fromJson(
            Map<String, Object?>.from(item),
          );
          if (seen.add(theme.id)) result.add(theme);
        } on Object {
          // Ignore invalid entries without discarding the other saved presets.
        }
      }
      return List.unmodifiable(result);
    } on Object {
      // A malformed preference must never prevent the music library from opening.
      return const [];
    }
  }

  static AuralisTheme readCurrentTheme(SharedPreferences preferences) {
    final activeId = preferences.getString(_activeThemeKey);
    if (activeId != null) {
      for (final preset in ThemePreset.values) {
        final theme = preset.palette;
        if (theme.id == activeId) return theme;
      }
      for (final theme in readCustomThemes(preferences)) {
        if (theme.id == activeId) return theme;
      }
    }
    return AuralisTheme.fromPreset(readThemePreset(preferences));
  }

  Future<void> load({bool deferSecondary = false}) async {
    final revision = ++_loadRevision;
    await library.reconcileBackupTracks();
    final loadedTracks = await library.tracks();
    if (_disposed || revision != _loadRevision) return;

    tracks = loadedTracks;
    // The full track query already contains the favorite flag; avoid a
    // duplicate database query and preserve the same title ordering.
    favorites = loadedTracks
        .where((track) => track.favorite)
        .toList(growable: false);

    if (deferSecondary) {
      notifyListeners();
      unawaited(_loadSecondaryCollections(revision));
      // Queue restoration is scheduled after the first frame by the shell.
      return;
    }

    final secondary = await Future.wait<Object>([
      library.playlists(),
      library.playlistPreviews(),
    ]);
    if (_disposed || revision != _loadRevision) return;
    playlists = secondary[0] as List<Map<String, Object?>>;
    playlistTracks = secondary[1] as Map<String, List<Track>>;
    notifyListeners();
    await restoreQueue();
  }

  Future<void> _loadSecondaryCollections(int revision) async {
    try {
      final secondary = await Future.wait<Object>([
        library.playlists(),
        library.playlistPreviews(),
      ]);
      if (_disposed || revision != _loadRevision) return;
      playlists = secondary[0] as List<Map<String, Object?>>;
      playlistTracks = secondary[1] as Map<String, List<Track>>;
      notifyListeners();
    } on Object catch (error) {
      // Secondary collections should not prevent the core music library opening.
      debugPrint('Could not load playlist data: $error');
    }
  }

  Future<void> restoreQueue() async {
    if (playback.currentQueue.isNotEmpty || tracks.isEmpty) return;
    final ids = preferences.getStringList('last_queue') ?? const <String>[];
    final byId = {for (final track in tracks) track.id: track};
    final restored = ids.map((id) => byId[id]).whereType<Track>().toList();
    final savedTrackId = preferences.getString('last_track_id');

    // A deliberate Stop clears the active queue, but the last track and
    // playback position remain available for the home-widget Play action.
    if (restored.isEmpty) {
      Track? fallbackTrack = savedTrackId == null ? null : byId[savedTrackId];
      for (final recentId in recentIds) {
        if (fallbackTrack != null) break;
        fallbackTrack = byId[recentId];
      }
      if (fallbackTrack != null) restored.add(fallbackTrack);
    }
    if (restored.isEmpty) return;

    final selected = restored.indexWhere((track) => track.id == savedTrackId);
    final fallback = (preferences.getInt('last_queue_index') ?? 0).clamp(
      0,
      restored.length - 1,
    );
    final index = selected < 0 ? fallback : selected;
    final duration = restored[index].duration;
    final savedPosition = Duration(
      milliseconds: selected < 0
          ? 0
          : preferences.getInt('last_position_ms') ?? 0,
    );
    final position = duration <= Duration.zero
        ? Duration.zero
        : Duration(
            milliseconds: savedPosition.inMilliseconds.clamp(
              0,
              duration.inMilliseconds,
            ),
          );
    await playback.restoreQueue(
      restored,
      initialIndex: index,
      initialPosition: position,
    );
  }

  Future<int?> importFiles() async {
    final files = await FilePicker.pickFiles(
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
    );
    if (files.isEmpty) return null;
    return _importPaths(
      files.map((file) => file.path).whereType<String>(),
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
    await preferences.setString(_activeThemeKey, preset.palette.id);
    notifyListeners();
  }

  Future<void> selectTheme(String themeId) async {
    for (final preset in ThemePreset.values) {
      if (preset.palette.id == themeId) {
        await setTheme(preset);
        return;
      }
    }
    final exists = customThemes.any((theme) => theme.id == themeId);
    if (!exists) throw StateError('The selected theme no longer exists.');
    await preferences.setString(_activeThemeKey, themeId);
    notifyListeners();
  }

  Future<void> saveCustomTheme(AuralisTheme theme) async {
    final name = theme.name.trim();
    if (!theme.id.startsWith('custom:') || name.isEmpty || name.length > 32) {
      throw ArgumentError('A custom theme needs a valid ID and a name of 1–32 characters.');
    }
    final normalized = theme.copyWith(name: name);
    final presets = customThemes
        .where((item) => item.id != normalized.id)
        .toList(growable: true);
    presets.insert(0, normalized);
    await preferences.setString(
      _customThemesKey,
      jsonEncode(presets.map((item) => item.toJson()).toList()),
    );
    await preferences.setString(_activeThemeKey, normalized.id);
    notifyListeners();
  }

  Future<void> deleteCustomTheme(String themeId) async {
    final remaining = customThemes
        .where((theme) => theme.id != themeId)
        .toList(growable: false);
    if (remaining.length == customThemes.length) return;
    await preferences.setString(
      _customThemesKey,
      jsonEncode(remaining.map((theme) => theme.toJson()).toList()),
    );
    if (preferences.getString(_activeThemeKey) == themeId) {
      await setTheme(ThemePreset.obsidian);
    } else {
      notifyListeners();
    }
  }

  Future<void> toggleFavorite(Track track) async {
    await library.setFavorite(track, !track.favorite);
    await load();
  }

  Future<void> setTracksFavorite(Iterable<Track> selected, bool favorite) async {
    final ids = selected.map((track) => track.id).toSet().toList();
    if (ids.isEmpty) return;
    await library.setTracksFavorite(ids, favorite);
    await load();
  }

  Future<void> deleteTrack(Track track) async {
    final queueIndex = playback.currentQueue.indexWhere(
      (item) => item.id == track.id,
    );
    if (queueIndex >= 0) {
      await playback.removeQueueItemAt(queueIndex);
    }

    await library.deleteTrack(track.id);
    tracks = await library.tracks();
    favorites = await library.favorites();
    playlistTracks = await library.playlistPreviews();
    await preferences.setStringList(
      'recent_track_ids',
      recentIds.where((id) => id != track.id).toList(growable: false),
    );
    notifyListeners();
  }

  Future<void> deleteTracks(Iterable<Track> selected) async {
    final ids = selected.map((track) => track.id).toSet().toList();
    if (ids.isEmpty) return;

    final selectedIds = ids.toSet();
    final queueIndexes = playback.currentQueue.asMap().entries
        .where((entry) => selectedIds.contains(entry.value.id))
        .map((entry) => entry.key)
        .toList()
      ..sort((a, b) => b.compareTo(a));
    for (final index in queueIndexes) {
      await playback.removeQueueItemAt(index);
    }

    await library.deleteTracks(ids);
    tracks = await library.tracks();
    favorites = await library.favorites();
    playlistTracks = await library.playlistPreviews();
    await preferences.setStringList(
      'recent_track_ids',
      recentIds.where((id) => !selectedIds.contains(id)).toList(growable: false),
    );
    notifyListeners();
  }

  Future<void> updateTrackMetadata(
    Track track, {
    required String title,
    required String artist,
    required String album,
    String? albumArtist,
    String? genre,
    int? trackNumber,
    String? artworkSourcePath,
  }) async {
    await library.updateTrackMetadata(
      trackId: track.id,
      title: title,
      artist: artist,
      album: album,
      albumArtist: albumArtist,
      genre: genre,
      trackNumber: trackNumber,
      artworkSourcePath: artworkSourcePath,
    );

    final refreshedTracks = await library.tracks();
    final updatedTrack = refreshedTracks
        .where((item) => item.id == track.id)
        .firstOrNull;
    if (updatedTrack == null) {
      throw StateError('The edited track could not be reloaded.');
    }

    tracks = refreshedTracks;
    favorites = await library.favorites();
    playlistTracks = await library.playlistPreviews();
    playback.updateTrackMetadata(updatedTrack);
    notifyListeners();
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

  Future<void> addTracksToPlaylist(
    String playlistId,
    Iterable<Track> selected,
  ) async {
    final tracks = selected.toList(growable: false);
    if (tracks.isEmpty) return;
    await library.addTracksToPlaylist(playlistId, tracks);
    playlistTracks = await library.playlistPreviews();
    notifyListeners();
  }

  Future<void> removeFromPlaylist(String playlistId, Track track) async {
    await library.removeFromPlaylist(playlistId, track.id);
    playlistTracks = await library.playlistPreviews();
    notifyListeners();
  }

  Future<void> play(Track track, {List<Track>? source}) async {
    _resetListeningSession();
    await playback.playTrack(track, source ?? tracks);
  }

  Future<void> playAll(List<Track> list) async {
    _resetListeningSession();
    await playback.playTracks(list);
  }

  MediaItem mediaItem(Track track) => MediaItem(
    id: track.id,
    title: track.title,
    artist: track.artist,
    album: track.album,
    duration: track.duration,
    artUri: track.artworkUri,
    extras: {'path': track.playbackLocation},
  );

  Future<void> disposeAsync() async {
    _homeWidgetChannel.setMethodCallHandler(null);
    _disposed = true;
    _playStatsNotifyTimer?.cancel();
    _playStatsNotifyTimer = null;
    await discovery.close();
    await _playSubscription.cancel();
    await _queueSubscription.cancel();
    await playback.dispose();
    await library.dispose();
  }
}

Future<AppController> initializeApp() async {
  // Start independent storage initialization together to reduce cold-start wait.
  final libraryFuture = LibraryStore.open();
  final preferencesFuture = SharedPreferences.getInstance();
  final library = await libraryFuture;
  final preferences = await preferencesFuture;
  await migrateThemePreference(preferences);
  final notificationAccent = AppController.readCurrentTheme(preferences).accent;
  final handler = await AudioService.init(
    builder: AuralisPlaybackHandler.new,
    config: AudioServiceConfig(
      // Let Android wake the headless audio service for media-button actions.
      androidResumeOnClick: true,
      androidNotificationChannelId: 'dev.auralis.music.playback.v2',
      androidNotificationChannelName: 'Auralis playback',
      androidNotificationChannelDescription:
          'Music playback controls and current track information',
      notificationColor: notificationAccent,
      androidNotificationIcon: 'drawable/auralis_notification',
      // Keep the foreground service and its notification visible when paused.
      // audio_service requires ongoing=true to be paired with stop-on-pause.
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: false,
      artDownscaleWidth: 512,
      artDownscaleHeight: 512,
    ),
  );
  final playback = handler;
  final controller = AppController(library, playback, preferences);
  // Device permission lookup does not depend on audio setup; overlap it
  // with the sequential audio initialization before decoding stored tracks.
  final discoveryPreparation = controller.discovery.prepare();
  await playback.restoreAudioEffects(
    equalizerEnabled: controller.equalizerEnabled,
    gains: controller.equalizerGains,
  );
  await playback.initAudioSession();
  await discoveryPreparation;
  await controller.load(deferSecondary: true);
  // AudioService may start this Flutter engine headlessly from a media-button
  // broadcast. Restore the last queue here, before any UI frame is required.
  await controller.restoreQueue();

  // A media-button broadcast can arrive before audio_service has attached its
  // Dart listener. The native widget receiver persists that cold-start request
  // so it can be replayed after the last queue has been restored.
  // The marker is written by Android outside the Dart preferences cache.
  await preferences.reload();
  final pendingWidgetPlay =
      preferences.getBool(_pendingWidgetPlayPreferenceKey) ?? false;
  if (pendingWidgetPlay) {
    await preferences.remove(_pendingWidgetPlayPreferenceKey);
    if (!playback.playbackState.value.playing &&
        playback.currentQueue.isNotEmpty) {
      await playback.play();
    }
  }

  // Do not dispatch pending widget seek commands until the local library is ready.
  try {
    await _homeWidgetChannel.invokeMethod<void>('widgetBridgeReady');
  } on Object {
    // The app remains usable when the native widget bridge is unavailable.
  }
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
  final activeTheme = AppController.readCurrentTheme(preferences);
  await preferences.setString('active_theme_id', activeTheme.id);
}

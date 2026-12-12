import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

import 'track.dart';

class AuralisPlaybackHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  AuralisPlaybackHandler() {
    _playerStateSubscription = _player.playerStateStream.listen(
      _broadcastState,
      onError: (Object error, StackTrace stack) {
        playbackState.add(
          playbackState.value.copyWith(
            playing: false,
            processingState: AudioProcessingState.error,
            errorMessage: error.toString(),
          ),
        );
      },
    );
    _indexSubscription = _player.currentIndexStream.listen(
      _setCurrentMediaItem,
    );
    _positionSubscription = _player.positionStream.listen((position) {
      playbackState.add(playbackState.value.copyWith(updatePosition: position));
    });
    _sessionSubscription = _player.androidAudioSessionIdStream
        .distinct()
        .listen((id) {
          if (id == null) {
            _equalizerSessionId = null;
          } else {
            unawaited(
              _applyEqualizerGains().catchError((Object _) {
                // A device may not offer an equalizer for every output.
              }),
            );
          }
        });
  }

  final AndroidEqualizer equalizer = AndroidEqualizer();
  late final AudioPlayer _player = AudioPlayer(
    audioPipeline: AudioPipeline(androidAudioEffects: [equalizer]),
  );
  List<double>? _pendingEqualizerGains;
  int? _equalizerSessionId;
  int _equalizerRevision = 0;
  int _appliedEqualizerRevision = -1;
  Future<void>? _equalizerJob;
  late final StreamSubscription<int?> _sessionSubscription;
  late final StreamSubscription<PlayerState> _playerStateSubscription;
  late final StreamSubscription<int?> _indexSubscription;
  late final StreamSubscription<Duration> _positionSubscription;
  List<Track> _tracks = const [];
  int? _selectedQueueIndex;
  int? _pendingStartIndex;
  Duration? _pendingStartPosition;
  bool _shuffle = false;
  AudioServiceRepeatMode _repeat = AudioServiceRepeatMode.none;

  AudioPlayer get player => _player;
  Future<AndroidEqualizerParameters> get equalizerParameters =>
      equalizer.parameters;
  List<Track> get currentQueue => _tracks;
  int? get currentTrackIndex => _player.currentIndex;

  Track? get nextTrack {
    final index = _adjacentTrackIndex(next: true);
    return index == null || index < 0 || index >= _tracks.length
        ? null
        : _tracks[index];
  }

  Track? get previousTrack {
    final index = _adjacentTrackIndex(next: false);
    return index == null || index < 0 || index >= _tracks.length
        ? null
        : _tracks[index];
  }

  int? _adjacentTrackIndex({required bool next}) {
    final state = _player.sequenceState;
    final currentIndex = _selectedQueueIndex ?? state.currentIndex;
    if (currentIndex == null || _tracks.isEmpty) return null;

    final playOrder = state.shuffleModeEnabled &&
            state.shuffleIndices.length == _tracks.length
        ? state.shuffleIndices
        : List<int>.generate(_tracks.length, (index) => index);
    final currentOrderIndex = playOrder.indexOf(currentIndex);
    if (currentOrderIndex < 0) return null;

    if (!next) {
      return currentOrderIndex > 0 ? playOrder[currentOrderIndex - 1] : null;
    }

    final nextOrderIndex = currentOrderIndex + 1;
    if (nextOrderIndex < playOrder.length) return playOrder[nextOrderIndex];

    final wrapsQueue =
        _repeat == AudioServiceRepeatMode.all ||
        _repeat == AudioServiceRepeatMode.group;
    return wrapsQueue && playOrder.isNotEmpty ? playOrder.first : null;
  }

  Future<void> restoreAudioEffects({
    required bool equalizerEnabled,
    required List<double> gains,
  }) async {
    _pendingEqualizerGains = List.unmodifiable(gains);
    _equalizerRevision++;
    try {
      await equalizer.setEnabled(equalizerEnabled);
      await _applyEqualizerGains();
    } on Exception {
      // Optional hardware support must not prevent the library from opening.
    }
  }

  Future<void> setEqualizerEnabled(bool enabled) async {
    await equalizer.setEnabled(enabled);
    if (enabled) await _applyEqualizerGains();
  }

  Future<void> setEqualizerGains(List<double> gains) {
    _pendingEqualizerGains = List.unmodifiable(gains);
    _equalizerRevision++;
    return _applyEqualizerGains();
  }

  Future<void> _applyEqualizerGains() => _equalizerJob ??=
      _drainEqualizerGains().whenComplete(() => _equalizerJob = null);

  Future<void> _drainEqualizerGains() async {
    while (true) {
      final session = _player.androidAudioSessionId;
      final gains = _pendingEqualizerGains;
      final revision = _equalizerRevision;
      if (session == null ||
          gains == null ||
          gains.isEmpty ||
          (session == _equalizerSessionId &&
              revision == _appliedEqualizerRevision))
        return;
      try {
        final parameters = await equalizerParameters.timeout(
          const Duration(seconds: 5),
        );
        for (
          var index = 0;
          index < parameters.bands.length && index < gains.length;
          index++
        ) {
          if (session != _player.androidAudioSessionId ||
              revision != _equalizerRevision)
            break;
          await parameters.bands[index].setGain(
            gains[index].clamp(parameters.minDecibels, parameters.maxDecibels),
          );
        }
      } on Exception {
        if (session != _player.androidAudioSessionId ||
            revision != _equalizerRevision)
          continue;
        rethrow;
      }
      if (session == _player.androidAudioSessionId &&
          revision == _equalizerRevision) {
        _equalizerSessionId = session;
        _appliedEqualizerRevision = revision;
      }
    }
  }

  Future<void> playTracks(List<Track> tracks, {int initialIndex = 0}) async {
    if (tracks.isEmpty) return;
    _tracks = List.unmodifiable(tracks);
    final index = initialIndex.clamp(0, tracks.length - 1).toInt();
    _selectedQueueIndex = index;
    _pendingStartIndex = null;
    _pendingStartPosition = null;
    final media = tracks.map(_mediaItem).toList();
    queue.add(media);
    final sources = tracks.map(_source).toList();
    await _player.setAudioSources(sources, initialIndex: index);
    _selectedQueueIndex = index;
    if (_player.currentIndex != index) {
      _pendingStartIndex = index;
      _pendingStartPosition = Duration.zero;
    }
    mediaItem.add(_mediaItem(_tracks[index]));
    _publishPlaybackState();
    await play();
  }

  Future<void> restoreQueue(
    List<Track> tracks, {
    int initialIndex = 0,
    Duration initialPosition = Duration.zero,
  }) async {
    if (tracks.isEmpty) return;
    _tracks = List.unmodifiable(tracks);
    queue.add(tracks.map(_mediaItem).toList());
    final index = initialIndex.clamp(0, tracks.length - 1).toInt();
    _selectedQueueIndex = index;
    _pendingStartIndex = null;
    _pendingStartPosition = null;
    await _player.setAudioSources(
      tracks.map(_source).toList(),
      preload: false,
      initialIndex: index,
      initialPosition: initialPosition,
    );
    _selectedQueueIndex = index;
    if (_player.currentIndex != index) {
      _pendingStartIndex = index;
      _pendingStartPosition = initialPosition;
    }
    mediaItem.add(_mediaItem(_tracks[index]));
    _publishPlaybackState();
  }

  Future<void> playTrack(Track track, List<Track> library) async {
    final index = library.indexWhere((item) => item.id == track.id);
    if (index < 0) {
      await playTracks([track]);
    } else {
      await playTracks(library, initialIndex: index);
    }
  }

  @override
  Future<void> play() async {
    final pendingIndex = _pendingStartIndex;
    if (pendingIndex != null &&
        pendingIndex >= 0 &&
        pendingIndex < _tracks.length) {
      await _player.seek(
        _pendingStartPosition ?? Duration.zero,
        index: pendingIndex,
      );
      _selectedQueueIndex = pendingIndex;
      mediaItem.add(_mediaItem(_tracks[pendingIndex]));
      if (_player.currentIndex == pendingIndex) {
        _pendingStartIndex = null;
        _pendingStartPosition = null;
      }
      _publishPlaybackState();
    } else if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }
    await _player.play();
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  // A full stop clears the active media session so Android can dismiss the
  // playback notification. Pause remains available through [pause].
  Future<void> stop() async {
    await _player.stop();
    await _player.clearAudioSources();
    _tracks = const [];
    _selectedQueueIndex = null;
    _pendingStartIndex = null;
    _pendingStartPosition = null;
    queue.add(const []);
    mediaItem.add(null);
  }

  @override
  Future<dynamic> customAction(String name, [Map<String, dynamic>? extras]) {
    if (name == 'toggleShuffle') {
      return setShuffleMode(
        _shuffle ? AudioServiceShuffleMode.none : AudioServiceShuffleMode.all,
      );
    }
    if (name == 'cycleRepeat') {
      final next = switch (_repeat) {
        AudioServiceRepeatMode.none => AudioServiceRepeatMode.all,
        AudioServiceRepeatMode.all => AudioServiceRepeatMode.one,
        _ => AudioServiceRepeatMode.none,
      };
      return setRepeatMode(next);
    }
    return super.customAction(name, extras);
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  Future<void> seekForTrack(String id, Duration position) async {
    final index = _player.currentIndex;
    if (index == null ||
        index < 0 ||
        index >= _tracks.length ||
        _tracks[index].id != id ||
        mediaItem.value?.id != id)
      return;
    await _player.seek(position, index: index);
  }

  @override
  Future<void> skipToNext() async {
    final sequenceState = _player.sequenceState;
    final currentIndex = _selectedQueueIndex ?? sequenceState.currentIndex;
    if (currentIndex == null || _tracks.isEmpty) return;

    final playOrder = sequenceState.shuffleModeEnabled &&
            sequenceState.shuffleIndices.length == _tracks.length
        ? sequenceState.shuffleIndices
        : List<int>.generate(_tracks.length, (index) => index);
    final currentOrderIndex = playOrder.indexOf(currentIndex);
    if (currentOrderIndex < 0) return;

    final nextOrderIndex = currentOrderIndex + 1;
    final wrapsQueue =
        nextOrderIndex >= playOrder.length &&
        (_repeat == AudioServiceRepeatMode.all ||
            _repeat == AudioServiceRepeatMode.group);
    final nextIndex = nextOrderIndex < playOrder.length
        ? playOrder[nextOrderIndex]
        : wrapsQueue
        ? playOrder.first
        : null;
    if (nextIndex == null) return;

    await _selectQueueIndex(nextIndex);
    if (wrapsQueue) await play();
  }

  Future<void> skipToPreviousTrack() async {
    final index = _adjacentTrackIndex(next: false);
    if (index == null) return;
    await _selectQueueIndex(index);
  }

  @override
  Future<void> skipToPrevious() async {
    if (_pendingStartIndex == null &&
        _player.position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    final index = _adjacentTrackIndex(next: false);
    if (index != null) await _selectQueueIndex(index);
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _tracks.length) return;
    await _selectQueueIndex(index);
    await play();
  }

  Future<void> _selectQueueIndex(int index) async {
    if (index < 0 || index >= _tracks.length) return;
    final previousIndex = _selectedQueueIndex;
    final previousPendingIndex = _pendingStartIndex;
    final previousPendingPosition = _pendingStartPosition;
    _selectedQueueIndex = index;
    _pendingStartIndex = index;
    _pendingStartPosition = Duration.zero;
    try {
      await _player.seek(Duration.zero, index: index);
    } on Object {
      _selectedQueueIndex = previousIndex;
      _pendingStartIndex = previousPendingIndex;
      _pendingStartPosition = previousPendingPosition;
      rethrow;
    }
    mediaItem.add(_mediaItem(_tracks[index]));
    if (_player.currentIndex == index) {
      _pendingStartIndex = null;
      _pendingStartPosition = null;
    }
    _publishPlaybackState();
  }

  @override
  Future<void> addQueueItem(MediaItem mediaItem) =>
      insertQueueItem(_tracks.length, mediaItem);

  @override
  Future<void> insertQueueItem(int index, MediaItem mediaItem) async {
    final track = _trackFrom(mediaItem);
    if (track == null) return;
    final safeIndex = index.clamp(0, _tracks.length).toInt();
    final selectedIndex = _selectedQueueIndex;
    final pendingIndex = _pendingStartIndex;
    if (selectedIndex != null && safeIndex <= selectedIndex) {
      _selectedQueueIndex = selectedIndex + 1;
    }
    if (pendingIndex != null && safeIndex <= pendingIndex) {
      _pendingStartIndex = pendingIndex + 1;
    }
    _tracks = [..._tracks]..insert(safeIndex, track);
    if (_player.audioSource == null) {
      await _player.setAudioSources([_source(track)]);
      _selectedQueueIndex = _player.currentIndex ?? 0;
      _pendingStartIndex = null;
      _pendingStartPosition = null;
    } else {
      await _player.insertAudioSource(safeIndex, _source(track));
    }
    queue.add(_tracks.map(_mediaItem).toList());
    _setCurrentMediaItem(_player.currentIndex ?? _selectedQueueIndex);
  }

  @override
  Future<void> removeQueueItemAt(int index) async {
    if (index < 0 || index >= _tracks.length) return;
    if (_tracks.length == 1) {
      await clearQueue();
      return;
    }
    _tracks = [..._tracks]..removeAt(index);
    final selectedIndex = _selectedQueueIndex;
    if (selectedIndex != null) {
      _selectedQueueIndex = index < selectedIndex
          ? selectedIndex - 1
          : index == selectedIndex
          ? index.clamp(0, _tracks.length - 1).toInt()
          : selectedIndex;
    }
    final pendingIndex = _pendingStartIndex;
    if (pendingIndex != null) {
      if (index < pendingIndex) {
        _pendingStartIndex = pendingIndex - 1;
      } else if (index == pendingIndex) {
        _pendingStartIndex = null;
        _pendingStartPosition = null;
      }
    }
    if (_player.audioSource != null) await _player.removeAudioSourceAt(index);
    queue.add(_tracks.map(_mediaItem).toList());
    _setCurrentMediaItem(_player.currentIndex ?? _selectedQueueIndex);
  }

  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    if (oldIndex < 0 ||
        oldIndex >= _tracks.length ||
        newIndex < 0 ||
        newIndex >= _tracks.length) {
      return;
    }
    final selectedId = _selectedQueueIndex == null
        ? null
        : _tracks[_selectedQueueIndex!].id;
    final pendingId = _pendingStartIndex == null
        ? null
        : _tracks[_pendingStartIndex!].id;
    final reordered = [..._tracks];
    final track = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, track);
    _tracks = reordered;
    if (selectedId != null) {
      final selectedIndex = _tracks.indexWhere((item) => item.id == selectedId);
      _selectedQueueIndex = selectedIndex < 0 ? null : selectedIndex;
    }
    if (pendingId != null) {
      final pendingIndex = _tracks.indexWhere((item) => item.id == pendingId);
      _pendingStartIndex = pendingIndex < 0 ? null : pendingIndex;
    }
    await _player.moveAudioSource(oldIndex, newIndex);
    queue.add(_tracks.map(_mediaItem).toList());
    _setCurrentMediaItem(_player.currentIndex ?? _selectedQueueIndex);
  }

  Future<void> clearQueue() async {
    await _player.pause();
    await _player.stop();
    _tracks = const [];
    _selectedQueueIndex = null;
    _pendingStartIndex = null;
    _pendingStartPosition = null;
    await _player.clearAudioSources();
    queue.add(const []);
    mediaItem.add(null);
  }

  void updateTrackMetadata(Track track) {
    final index = _tracks.indexWhere((item) => item.id == track.id);
    if (index < 0) return;

    final updatedTracks = [..._tracks];
    updatedTracks[index] = track;
    _tracks = List.unmodifiable(updatedTracks);

    final updatedQueue = _tracks.map(_mediaItem).toList(growable: false);
    queue.add(updatedQueue);
    if ((_player.currentIndex ?? _selectedQueueIndex) == index) {
      mediaItem.add(updatedQueue[index]);
    }
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final enabled = shuffleMode != AudioServiceShuffleMode.none;
    await _player.setShuffleModeEnabled(enabled);
    if (enabled) {
      await _player.shuffle();
    }
    _shuffle = enabled;
    _publishPlaybackState();
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    await _player.setLoopMode(switch (repeatMode) {
      AudioServiceRepeatMode.one => LoopMode.one,
      AudioServiceRepeatMode.all ||
      AudioServiceRepeatMode.group => LoopMode.all,
      AudioServiceRepeatMode.none => LoopMode.off,
    });
    _repeat = repeatMode;
    _publishPlaybackState();
  }

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  Future<void> initAudioSession() async {
    final session = await AudioSession.instance;
    await session.configure(AudioSessionConfiguration.music());
    // just_audio owns interruption, focus and becoming-noisy subscriptions.
    // Keeping a second set here caused duplicate pause/resume commands.
  }

  void _setCurrentMediaItem(int? index) {
    if (index == null || index < 0 || index >= _tracks.length) return;
    if (_pendingStartIndex != null && index != _pendingStartIndex) return;
    _selectedQueueIndex = index;
    if (_pendingStartIndex == index) {
      _pendingStartIndex = null;
      _pendingStartPosition = null;
    }
    mediaItem.add(_mediaItem(_tracks[index]));
    _publishPlaybackState();
  }

  void _broadcastState(PlayerState state) => _publishPlaybackState();

  void _publishPlaybackState() {
    final repeatIcon = switch (_repeat) {
      AudioServiceRepeatMode.none => 'drawable/audio_service_repeat',
      AudioServiceRepeatMode.all => 'drawable/audio_service_repeat_active',
      AudioServiceRepeatMode.one => 'drawable/audio_service_repeat_one',
      AudioServiceRepeatMode.group => 'drawable/audio_service_repeat_active',
    };
    final repeatLabel = switch (_repeat) {
      AudioServiceRepeatMode.none => 'Turn repeat on',
      AudioServiceRepeatMode.all => 'Repeat all',
      AudioServiceRepeatMode.one => 'Repeat one',
      AudioServiceRepeatMode.group => 'Repeat all',
    };
    final controls = <MediaControl>[
      MediaControl.skipToPrevious,
      if (_player.playing) MediaControl.pause else MediaControl.play,
      MediaControl.skipToNext,
      MediaControl.custom(
        androidIcon: _shuffle
            ? 'drawable/audio_service_shuffle_active'
            : 'drawable/audio_service_shuffle',
        label: _shuffle ? 'Turn shuffle off' : 'Turn shuffle on',
        name: 'toggleShuffle',
      ),
      MediaControl.custom(
        androidIcon: repeatIcon,
        label: repeatLabel,
        name: 'cycleRepeat',
      ),
      MediaControl.stop,
    ];
    playbackState.add(
      playbackState.value.copyWith(
        controls: controls,
        // Android 13+ derives media action slots from PlaybackState, not
        // from the legacy MediaStyle notification action list.
        systemActions: const {
          MediaAction.seek,
          MediaAction.skipToPrevious,
          MediaAction.skipToNext,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: switch (_player.processingState) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        },
        playing: _player.playing,
        updatePosition: _pendingStartPosition ?? _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _selectedQueueIndex ?? _player.currentIndex,
        shuffleMode: _shuffle
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
        repeatMode: _repeat,
      ),
    );
  }

  static final Uri _defaultNotificationArtworkUri = Uri.parse(
    'android.resource://dev.auralis.auralis/drawable/auralis_notification_default_v2',
  );

  static MediaItem _mediaItem(Track track) => MediaItem(
    id: track.id,
    title: track.title,
    artist: track.artist,
    album: track.album,
    duration: track.duration,
    artUri: track.artworkUri ?? _defaultNotificationArtworkUri,
    extras: {'path': track.playbackLocation},
  );

  static AudioSource _source(Track track) =>
      AudioSource.uri(track.playbackUri, tag: _mediaItem(track));

  Track? _trackFrom(MediaItem item) {
    final existing = _tracks.where((track) => track.id == item.id).firstOrNull;
    if (existing != null) return existing;
    final path = item.extras?['path'] as String?;
    if (path == null || path.isEmpty) return null;
    return Track(
      id: item.id,
      path: path,
      title: item.title,
      artist: item.artist ?? 'Unknown artist',
      album: item.album ?? 'Unknown album',
      durationMs: item.duration?.inMilliseconds ?? 0,
      artworkPath: item.artUri?.scheme == 'file'
          ? item.artUri!.toFilePath()
          : null,
    );
  }

  Future<void> dispose() async {
    await _playerStateSubscription.cancel();
    await _indexSubscription.cancel();
    await _sessionSubscription.cancel();
    await _positionSubscription.cancel();
    await _player.dispose();
    await super.stop();
  }
}

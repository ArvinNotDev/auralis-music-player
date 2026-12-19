import 'dart:async';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

import 'latest_request_queue.dart';
import 'queue_navigation.dart';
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
              _activateEqualizerForSession().catchError((Object _) {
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
  static const List<double> _equalizerControlFrequencies = [
    60.0,
    230.0,
    910.0,
    3600.0,
    14000.0,
  ];
  List<double>? _pendingEqualizerGains;
  bool _equalizerEnabled = false;
  int? _equalizerSessionId;
  int _equalizerRevision = 0;
  int _appliedEqualizerRevision = -1;
  Future<void>? _equalizerJob;
  late final StreamSubscription<int?> _sessionSubscription;
  late final StreamSubscription<PlayerState> _playerStateSubscription;
  late final StreamSubscription<int?> _indexSubscription;
  late final StreamSubscription<Duration> _positionSubscription;
  List<Track> _tracks = const [];
  List<Track>? _queueSource;
  List<Track>? _queueTrackSnapshot;
  List<Track>? _loadedQueueSnapshot;
  int? _selectedQueueIndex;
  int? _pendingStartIndex;
  Duration? _pendingStartPosition;
  final LatestRequestQueue _queueOperations = LatestRequestQueue();
  bool _shuffle = false;
  AudioServiceRepeatMode _repeat = AudioServiceRepeatMode.none;

  AudioPlayer get player => _player;
  Future<AndroidEqualizerParameters> get equalizerParameters =>
      equalizer.parameters;
  List<Track> get currentQueue => _tracks;
  int? get currentTrackIndex => _logicalCurrentQueueIndex;

  int? get _logicalCurrentQueueIndex {
    final pendingIndex = _pendingStartIndex;
    if (pendingIndex != null &&
        pendingIndex >= 0 &&
        pendingIndex < _tracks.length) {
      return pendingIndex;
    }

    final currentId = mediaItem.value?.id;
    if (currentId != null) {
      final mediaIndex = _tracks.indexWhere((track) => track.id == currentId);
      if (mediaIndex >= 0) return mediaIndex;
    }

    final playerIndex = _player.currentIndex;
    if (playerIndex != null &&
        playerIndex >= 0 &&
        playerIndex < _tracks.length) {
      return playerIndex;
    }

    final selectedIndex = _selectedQueueIndex;
    return selectedIndex != null &&
            selectedIndex >= 0 &&
            selectedIndex < _tracks.length
        ? selectedIndex
        : null;
  }

  List<int> _effectivePlayOrder(SequenceState state) {
    final order = QueueNavigation.effectiveOrder(
      queueLength: _tracks.length,
      shuffleEnabled: state.shuffleModeEnabled,
      shuffleIndices: state.shuffleIndices,
    );
    final currentIndex = _logicalCurrentQueueIndex;
    if (currentIndex != null && !order.contains(currentIndex)) {
      return List<int>.generate(_tracks.length, (index) => index);
    }
    return order;
  }

  bool get _repeatsAll =>
      _repeat == AudioServiceRepeatMode.all ||
      _repeat == AudioServiceRepeatMode.group;

  bool _hasSameTrackSequence(List<Track>? snapshot, List<Track> tracks) {
    if (snapshot == null || snapshot.length != tracks.length) return false;
    for (var index = 0; index < snapshot.length; index++) {
      final cached = snapshot[index];
      final next = tracks[index];
      if (cached.id != next.id ||
          cached.playbackLocation != next.playbackLocation ||
          cached.title != next.title ||
          cached.artist != next.artist ||
          cached.album != next.album ||
          cached.durationMs != next.durationMs ||
          cached.artworkPath != next.artworkPath ||
          cached.available != next.available ||
          cached.favorite != next.favorite) {
        return false;
      }
    }
    return true;
  }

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
    final currentIndex = _logicalCurrentQueueIndex;
    if (currentIndex == null || _tracks.isEmpty) return null;

    return QueueNavigation.adjacentIndex(
      order: _effectivePlayOrder(state),
      currentIndex: currentIndex,
      next: next,
      wrapsQueue: next && _repeatsAll,
    );
  }

  Future<void> restoreAudioEffects({
    required bool equalizerEnabled,
    required List<double> gains,
  }) async {
    _equalizerEnabled = equalizerEnabled;
    _pendingEqualizerGains = List.unmodifiable(gains);
    _equalizerRevision++;
    if (_player.androidAudioSessionId == null) return;
    try {
      await _activateEqualizerForSession();
    } on Exception {
      // Optional hardware support must not prevent the library from opening.
    }
  }

  Future<void> setEqualizerEnabled(bool enabled) async {
    _equalizerEnabled = enabled;
    // Keep the preference while no output session exists. It will be applied
    // as soon as Android creates a session for the next track.
    if (_player.androidAudioSessionId == null) return;
    await equalizer.setEnabled(enabled);
    if (enabled) await _applyEqualizerGains();
  }

  Future<void> _activateEqualizerForSession() async {
    if (_player.androidAudioSessionId == null) return;
    await equalizer.setEnabled(_equalizerEnabled);
    await _applyEqualizerGains();
  }

  Future<void> setEqualizerGains(List<double> gains) {
    _pendingEqualizerGains = List.unmodifiable(gains);
    _equalizerRevision++;
    return _applyEqualizerGains();
  }

  Future<void> _applyEqualizerGains() => _equalizerJob ??=
      _drainEqualizerGains().whenComplete(() => _equalizerJob = null);

  double _gainAtFrequency(List<double> gains, double frequency) {
    if (gains.isEmpty) return 0.0;

    double controlGain(int index) {
      if (gains.length == 1) return gains.first;
      final position =
          index * (gains.length - 1) / (_equalizerControlFrequencies.length - 1);
      final lower = position.floor();
      final upper = math.min(lower + 1, gains.length - 1).toInt();
      final fraction = position - lower;
      return gains[lower] + (gains[upper] - gains[lower]) * fraction;
    }

    if (frequency <= _equalizerControlFrequencies.first) return controlGain(0);
    for (var index = 0;
        index < _equalizerControlFrequencies.length - 1;
        index++) {
      final lowerFrequency = _equalizerControlFrequencies[index];
      final upperFrequency = _equalizerControlFrequencies[index + 1];
      if (frequency <= upperFrequency) {
        final ratio = (math.log(frequency) - math.log(lowerFrequency)) /
            (math.log(upperFrequency) - math.log(lowerFrequency));
        final lowerGain = controlGain(index);
        final upperGain = controlGain(index + 1);
        return lowerGain + (upperGain - lowerGain) * ratio;
      }
    }
    return controlGain(_equalizerControlFrequencies.length - 1);
  }

  Future<void> _drainEqualizerGains() async {
    while (true) {
      final session = _player.androidAudioSessionId;
      final gains = _pendingEqualizerGains;
      final revision = _equalizerRevision;
      if (session == null ||
          gains == null ||
          gains.isEmpty ||
          (session == _equalizerSessionId &&
              revision == _appliedEqualizerRevision)) {
        return;
      }
      try {
        final parameters = await equalizerParameters.timeout(
          const Duration(seconds: 5),
        );
        for (var index = 0; index < parameters.bands.length; index++) {
          if (session != _player.androidAudioSessionId ||
              revision != _equalizerRevision) {
            break;
          }
          final gain = _gainAtFrequency(
            gains,
            parameters.bands[index].centerFrequency,
          );
          await parameters.bands[index].setGain(
            gain.clamp(parameters.minDecibels, parameters.maxDecibels),
          );
        }
      } on Exception {
        if (session != _player.androidAudioSessionId ||
            revision != _equalizerRevision) {
          continue;
        }
        rethrow;
      }
      if (session == _player.androidAudioSessionId &&
          revision == _equalizerRevision) {
        _equalizerSessionId = session;
        _appliedEqualizerRevision = revision;
      }
    }
  }

  Future<void> playTracks(List<Track> tracks, {int initialIndex = 0}) {
    if (tracks.isEmpty) return Future<void>.value();

    // Lists supplied by one list view are stable while the user selects rows.
    // Reuse the immutable internal snapshot instead of copying and publishing
    // the entire queue for every tap.
    final sameQueue =
        identical(_queueSource, tracks) ||
        _hasSameTrackSequence(_queueTrackSnapshot, tracks);
    final requestedTracks = sameQueue
        ? _tracks
        : List<Track>.unmodifiable(tracks);
    final index = initialIndex.clamp(0, requestedTracks.length - 1).toInt();

    return _queueOperations.enqueue(
      (revision) async {
        try {
          final reuseLoadedQueue =
              _hasSameTrackSequence(_loadedQueueSnapshot, tracks) &&
              _player.audioSource != null;

          if (reuseLoadedQueue) {
            final state = _player.processingState;
            if (state == ProcessingState.ready ||
                state == ProcessingState.buffering ||
                state == ProcessingState.completed) {
              // Selecting within the active list only requires a seek.
              await _player.seek(Duration.zero, index: index);
            } else {
              // A lazy-restored or still-loading queue can be re-indexed
              // without rebuilding AudioSource objects or decoding a file.
              if (_player.playing) await _player.pause();
              if (!_queueOperations.isCurrent(revision)) return;
              await _player.setAudioSources(
                _player.audioSources.toList(growable: false),
                preload: false,
                initialIndex: index,
                initialPosition: Duration.zero,
              );
            }
          } else {
            if (_player.playing) await _player.pause();
            if (!_queueOperations.isCurrent(revision)) return;

            _loadedQueueSnapshot = null;
            // Keep selection responsive: just_audio loads the selected file
            // when play() is called instead of blocking this queue mutation.
            await _player.setAudioSources(
              requestedTracks.map(_source).toList(growable: false),
              preload: false,
              initialIndex: index,
              initialPosition: Duration.zero,
            );
            _loadedQueueSnapshot = requestedTracks;
          }
        } on Object catch (error, stackTrace) {
          // A newer tap supersedes this request; its interruption is expected.
          if (!_queueOperations.isCurrent(revision)) return;
          Error.throwWithStackTrace(error, stackTrace);
        }

        if (!_queueOperations.isCurrent(revision)) return;

        _selectedQueueIndex = index;
        if (_player.currentIndex == index) {
          _pendingStartIndex = null;
          _pendingStartPosition = null;
        } else {
          _pendingStartIndex = index;
          _pendingStartPosition = Duration.zero;
        }
        if (mediaItem.value?.id != requestedTracks[index].id) {
          mediaItem.add(_mediaItem(requestedTracks[index]));
        }
        _publishPlaybackState();
        await _startPlaybackForRevision(revision);
      },
      onRequested: (_) {
        _queueSource = tracks;
        if (!sameQueue) {
          _queueTrackSnapshot = requestedTracks;
          _tracks = requestedTracks;
          queue.add(requestedTracks.map(_mediaItem).toList(growable: false));
        }
        _selectedQueueIndex = index;
        _pendingStartIndex = index;
        _pendingStartPosition = Duration.zero;
      },
    );
  }

  Future<void> restoreQueue(
    List<Track> tracks, {
    int initialIndex = 0,
    Duration initialPosition = Duration.zero,
  }) {
    if (tracks.isEmpty) return Future<void>.value();

    final restoredTracks = List<Track>.unmodifiable(tracks);
    final index = initialIndex.clamp(0, restoredTracks.length - 1).toInt();

    return _queueOperations.enqueue(
      (revision) async {
        try {
          // Warm the restored track during startup so the first user Play
          // command does not pay the initial decoder and audio-session cost.
          // Other playlist items remain lazily prepared by just_audio.
          _loadedQueueSnapshot = null;
          final sources = restoredTracks.map(_source).toList(growable: false);
          try {
            await _player.setAudioSources(
              sources,
              preload: true,
              initialIndex: index,
              initialPosition: initialPosition,
            );
          } on Object {
            if (!_queueOperations.isCurrent(revision)) return;

            // A stale or inaccessible resume file must not block app startup.
            // Retain the queue and defer the actual file error until playback.
            await _player.setAudioSources(
              sources,
              preload: false,
              initialIndex: index,
              initialPosition: initialPosition,
            );
          }
          _loadedQueueSnapshot = restoredTracks;
        } on Object catch (error, stackTrace) {
          if (!_queueOperations.isCurrent(revision)) return;
          Error.throwWithStackTrace(error, stackTrace);
        }

        if (!_queueOperations.isCurrent(revision)) return;

        _selectedQueueIndex = index;
        if (_player.currentIndex != index) {
          _pendingStartIndex = index;
          _pendingStartPosition = initialPosition;
        } else {
          _pendingStartIndex = null;
          _pendingStartPosition = null;
        }
        mediaItem.add(_mediaItem(restoredTracks[index]));
        _publishPlaybackState();
      },
      onRequested: (_) {
        _queueSource = restoredTracks;
        _queueTrackSnapshot = restoredTracks;
        _tracks = restoredTracks;
        _selectedQueueIndex = index;
        _pendingStartIndex = index;
        _pendingStartPosition = initialPosition;
        queue.add(restoredTracks.map(_mediaItem).toList(growable: false));
      },
    );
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
    await _queueOperations.waitForIdle();
    await _startPlaybackForRevision(_queueOperations.revision);
  }

  Future<void> _startPlaybackForRevision(int revision) async {
    try {
      if (!_queueOperations.isCurrent(revision)) return;

      final pendingIndex = _pendingStartIndex;
      if (pendingIndex != null &&
          pendingIndex >= 0 &&
          pendingIndex < _tracks.length) {
        final selectedIndex = _selectedQueueIndex ?? pendingIndex;
        if (_player.processingState == ProcessingState.idle) {
          // setAudioSources already stored this initial index and position.
          // Let play() trigger loading in the background instead of awaiting
          // load() here and blocking the first interaction on the UI.
          _selectedQueueIndex = selectedIndex;
          _pendingStartIndex = null;
          _pendingStartPosition = null;
          mediaItem.add(_mediaItem(_tracks[selectedIndex]));
          _publishPlaybackState();
        } else {
          await _ensureAudioReadyForSeek();
          if (!_queueOperations.isCurrent(revision)) return;

          await _player.seek(
            _pendingStartPosition ?? Duration.zero,
            index: selectedIndex,
          );
          if (!_queueOperations.isCurrent(revision)) return;

          _selectedQueueIndex = selectedIndex;
          mediaItem.add(_mediaItem(_tracks[selectedIndex]));
          if (_player.currentIndex == selectedIndex) {
            _pendingStartIndex = null;
            _pendingStartPosition = null;
          }
          _publishPlaybackState();
        }
      } else if (_player.processingState == ProcessingState.completed) {
        await _player.seek(Duration.zero);
        if (!_queueOperations.isCurrent(revision)) return;
      }

      if (!_queueOperations.isCurrent(revision)) return;

      // just_audio's play Future lasts for the whole playback session.
      // Do not hold the queue mutation lock until the song ends.
      unawaited(
        _player.play().catchError((Object error, StackTrace stackTrace) {
          if (!_queueOperations.isCurrent(revision)) return;
          playbackState.add(
            playbackState.value.copyWith(
              playing: false,
              processingState: AudioProcessingState.error,
              errorMessage: error.toString(),
            ),
          );
        }),
      );
    } on Object catch (error, stackTrace) {
      if (!_queueOperations.isCurrent(revision)) return;
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  // A full stop clears the active media session so Android can dismiss the
  // playback notification. Pause remains available through [pause].
  Future<void> stop() => _queueOperations.enqueue((revision) async {
    try {
      await _player.stop();
      if (!_queueOperations.isCurrent(revision)) return;
      await _player.clearAudioSources();
      if (!_queueOperations.isCurrent(revision)) return;

      _tracks = const [];
      _queueSource = null;
      _queueTrackSnapshot = null;
      _loadedQueueSnapshot = null;
      _selectedQueueIndex = null;
      _pendingStartIndex = null;
      _pendingStartPosition = null;
      queue.add(const []);
      mediaItem.add(null);
    } on Object catch (error, stackTrace) {
      if (!_queueOperations.isCurrent(revision)) return;
      Error.throwWithStackTrace(error, stackTrace);
    }
  });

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
    final currentIndex = _logicalCurrentQueueIndex;
    if (currentIndex == null || _tracks.isEmpty) return;

    final order = _effectivePlayOrder(sequenceState);
    final currentOrderIndex = order.indexOf(currentIndex);
    if (currentOrderIndex < 0) return;

    final wrapsQueue = currentOrderIndex == order.length - 1 && _repeatsAll;
    final nextIndex = QueueNavigation.adjacentIndex(
      order: order,
      currentIndex: currentIndex,
      next: true,
      wrapsQueue: _repeatsAll,
    );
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

  Future<void> _selectQueueIndex(int index) {
    if (index < 0 || index >= _tracks.length) {
      return Future<void>.value();
    }

    return _queueOperations.enqueue(
      (revision) async {
        try {
          await _ensureAudioReadyForSeek();
          if (!_queueOperations.isCurrent(revision)) return;

          // just_audio 0.10.6 drops seek requests received during Loading and
          // clears the queued initial seek values. Never seek before Ready.
          await _player.seek(Duration.zero, index: index);
        } on Object catch (error, stackTrace) {
          if (!_queueOperations.isCurrent(revision)) return;
          if (_pendingStartIndex == index) {
            _pendingStartIndex = null;
            _pendingStartPosition = null;
            final currentId = mediaItem.value?.id;
            final activeIndex = currentId == null
                ? _player.currentIndex
                : _tracks.indexWhere((track) => track.id == currentId);
            _selectedQueueIndex = activeIndex != null &&
                    activeIndex >= 0 &&
                    activeIndex < _tracks.length
                ? activeIndex
                : null;
            _publishPlaybackState();
          }
          Error.throwWithStackTrace(error, stackTrace);
        }

        if (!_queueOperations.isCurrent(revision)) return;

        _selectedQueueIndex = index;
        if (mediaItem.value?.id != _tracks[index].id) {
          mediaItem.add(_mediaItem(_tracks[index]));
        }
        if (_player.currentIndex == index) {
          _pendingStartIndex = null;
          _pendingStartPosition = null;
        }
        _publishPlaybackState();
      },
      onRequested: (_) {
        // Keep Next/Previous taps relative to the most recent requested index.
        _selectedQueueIndex = index;
        _pendingStartIndex = index;
        _pendingStartPosition = Duration.zero;
      },
    );
  }

  Future<void> _ensureAudioReadyForSeek() async {
    if (_player.audioSource == null) {
      throw StateError('There is no audio source to select.');
    }

    if (_player.processingState == ProcessingState.idle) {
      await _player.load();
    }

    if (_player.processingState == ProcessingState.loading) {
      await _player.processingStateStream.firstWhere(
        (state) => state != ProcessingState.loading,
      );
    }

    if (_player.processingState != ProcessingState.ready &&
        _player.processingState != ProcessingState.buffering &&
        _player.processingState != ProcessingState.completed) {
      throw StateError('The audio source could not be loaded.');
    }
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
    _queueSource = null;
    _queueTrackSnapshot = null;
    _loadedQueueSnapshot = null;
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
    _queueSource = null;
    _queueTrackSnapshot = null;
    _loadedQueueSnapshot = null;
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
    _queueSource = null;
    _queueTrackSnapshot = null;
    _loadedQueueSnapshot = null;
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

  Future<void> clearQueue() => _queueOperations.enqueue((revision) async {
    try {
      await _player.pause();
      if (!_queueOperations.isCurrent(revision)) return;
      await _player.stop();
      if (!_queueOperations.isCurrent(revision)) return;

      _tracks = const [];
      _queueSource = null;
      _queueTrackSnapshot = null;
      _loadedQueueSnapshot = null;
      _selectedQueueIndex = null;
      _pendingStartIndex = null;
      _pendingStartPosition = null;
      await _player.clearAudioSources();
      if (!_queueOperations.isCurrent(revision)) return;
      queue.add(const []);
      mediaItem.add(null);
    } on Object catch (error, stackTrace) {
      if (!_queueOperations.isCurrent(revision)) return;
      Error.throwWithStackTrace(error, stackTrace);
    }
  });

  void updateTrackMetadata(Track track) {
    final index = _tracks.indexWhere((item) => item.id == track.id);
    if (index < 0) return;

    final updatedTracks = [..._tracks];
    updatedTracks[index] = track;
    _tracks = List.unmodifiable(updatedTracks);
    _queueSource = null;
    _queueTrackSnapshot = null;
    _loadedQueueSnapshot = null;

    final updatedQueue = _tracks.map(_mediaItem).toList(growable: false);
    queue.add(updatedQueue);
    if ((_player.currentIndex ?? _selectedQueueIndex) == index) {
      mediaItem.add(updatedQueue[index]);
    }
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final enabled = shuffleMode != AudioServiceShuffleMode.none;

    // just_audio creates the shuffled order before enabling shuffle.
    if (enabled && _player.audioSource != null) {
      await _player.shuffle();
    }
    await _player.setShuffleModeEnabled(enabled);
    _shuffle = _player.shuffleModeEnabled;

    // Shuffle changes traversal order, not the queue itself. Restore the
    // source-order queue if a platform callback left its observable empty.
    if (_tracks.isNotEmpty && queue.value.isEmpty) {
      queue.add(_tracks.map(_mediaItem).toList(growable: false));
    }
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

  /// Cycles the player control through Off → Repeat all → Repeat one → Shuffle.
  Future<void> cyclePlaybackMode() async {
    if (_shuffle) {
      await setShuffleMode(AudioServiceShuffleMode.none);
      return;
    }

    switch (_repeat) {
      case AudioServiceRepeatMode.none:
        await setRepeatMode(AudioServiceRepeatMode.all);
        return;
      case AudioServiceRepeatMode.all:
        await setRepeatMode(AudioServiceRepeatMode.one);
        return;
      case AudioServiceRepeatMode.one:
        await setRepeatMode(AudioServiceRepeatMode.none);
        await setShuffleMode(AudioServiceShuffleMode.all);
        return;
      case AudioServiceRepeatMode.group:
        await setRepeatMode(AudioServiceRepeatMode.one);
        return;
    }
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
        queueIndex: _logicalCurrentQueueIndex,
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

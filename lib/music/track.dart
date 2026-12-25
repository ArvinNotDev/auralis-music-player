class Track {
  const Track({
    required this.id,
    required this.path,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    this.trackNumber,
    this.favorite = false,
    this.playCount = 0,
    this.playScore = 0.0,
    this.artworkPath,
    this.importOrder = 0,
    this.mediaUri,
    this.sourceFolder,
    this.fileName,
    this.albumArtist,
    this.genre,
    this.available = true,
  });

  final String id;
  final String path;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final int? trackNumber;
  final bool favorite;
  final int playCount;
  final double playScore;
  final String? artworkPath;
  final int importOrder;
  final String? mediaUri, sourceFolder, fileName, albumArtist, genre;
  final bool available;
  bool get isBackupPlaceholder => path.startsWith('backup:');
  String get playbackLocation => mediaUri ?? path;

  Uri? get artworkUri {
    final value = artworkPath?.trim();
    if (value == null || value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri != null && uri.hasScheme) return uri;
    return Uri.file(value);
  }

  Uri get playbackUri => playbackLocation.startsWith('content:')
      ? Uri.parse(playbackLocation)
      : Uri.file(playbackLocation);

  Duration get duration => Duration(milliseconds: durationMs);
  Track copyWithPlayCount(int value) => copyWithListeningStats(value, playScore);

  Track copyWithListeningStats(int count, double score) => Track(
    id: id,
    path: path,
    title: title,
    artist: artist,
    album: album,
    durationMs: durationMs,
    trackNumber: trackNumber,
    favorite: favorite,
    playCount: count,
    playScore: score,
    artworkPath: artworkPath,
    importOrder: importOrder,
    mediaUri: mediaUri,
    sourceFolder: sourceFolder,
    fileName: fileName,
    albumArtist: albumArtist,
    genre: genre,
    available: available,
  );


  factory Track.fromMap(Map<String, Object?> map, {bool useMedia = true}) =>
      Track(
        id: map['id']! as String,
        path: map['path']! as String,
        title: map['title']! as String,
        artist: map['artist']! as String,
        album: map['album']! as String,
        durationMs: map['duration_ms'] as int? ?? 0,
        trackNumber: map['track_number'] as int?,
        favorite: (map['favorite'] as int? ?? 0) == 1,
        playCount: map['play_count'] as int? ?? 0,
        playScore: (map['play_score'] as num?)?.toDouble() ??
            (map['play_count'] as int? ?? 0) * .1,
        artworkPath: map['artwork_path'] as String?,
        importOrder: map['import_order'] as int? ?? 0,
        mediaUri: useMedia && (map['available'] as int? ?? 1) == 1
            ? map['media_uri'] as String?
            : null,
        sourceFolder: map['folder'] as String?,
        fileName: map['file_name'] as String?,
        albumArtist: map['album_artist'] as String?,
        genre: map['genre'] as String?,
        available:
            (map['available'] as int? ?? 1) == 1 &&
            !(map['path'] as String).startsWith('backup:'),
      );

  Map<String, Object?> toMap() => {
    'id': id,
    'path': path,
    'title': title,
    'artist': artist,
    'album': album,
    'duration_ms': durationMs,
    'track_number': trackNumber,
    'favorite': favorite ? 1 : 0,
    'play_count': playCount,
    'play_score': playScore,
    'artwork_path': artworkPath,
    'available': available ? 1 : 0,
  };
}

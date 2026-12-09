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
    this.artworkPath,
    this.importOrder = 0,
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
  final String? artworkPath;
  final int importOrder;

  Duration get duration => Duration(milliseconds: durationMs);

  factory Track.fromMap(Map<String, Object?> map) => Track(
    id: map['id']! as String,
    path: map['path']! as String,
    title: map['title']! as String,
    artist: map['artist']! as String,
    album: map['album']! as String,
    durationMs: map['duration_ms'] as int? ?? 0,
    trackNumber: map['track_number'] as int?,
    favorite: (map['favorite'] as int? ?? 0) == 1,
    playCount: map['play_count'] as int? ?? 0,
    artworkPath: map['artwork_path'] as String?,
    importOrder: map['import_order'] as int? ?? 0,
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
    'artwork_path': artworkPath,
  };
}

import 'package:auralis/music/track.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('track survives a database row round trip', () {
    const track = Track(
      id: 'C:/Music/song.flac',
      path: 'C:/Music/song.flac',
      title: 'Northbound',
      artist: 'Auralis Sample',
      album: 'Test Album',
      durationMs: 187000,
      trackNumber: 4,
      favorite: true,
      playCount: 9,
    );

    final restored = Track.fromMap(track.toMap());

    expect(restored.id, track.id);
    expect(restored.path, track.path);
    expect(restored.title, track.title);
    expect(restored.artist, track.artist);
    expect(restored.album, track.album);
    expect(restored.duration, const Duration(minutes: 3, seconds: 7));
    expect(restored.trackNumber, 4);
    expect(restored.favorite, isTrue);
    expect(restored.playCount, 9);
  });

  test('copyWithPlayCount changes only the play count', () {
    const track = Track(
      id: 'song-1',
      path: '/music/song.flac',
      title: 'Northbound',
      artist: 'Auralis Sample',
      album: 'Test Album',
      durationMs: 187000,
      trackNumber: 4,
      favorite: true,
      playCount: 9,
      artworkPath: '/art/song.jpg',
      importOrder: 12,
      mediaUri: 'content://media/song-1',
      sourceFolder: '/music',
      fileName: 'song.flac',
      albumArtist: 'Auralis Sample',
      genre: 'Electronic',
      available: true,
    );

    final updated = track.copyWithPlayCount(10);

    expect(updated.playCount, 10);
    expect(updated.id, track.id);
    expect(updated.path, track.path);
    expect(updated.title, track.title);
    expect(updated.artist, track.artist);
    expect(updated.album, track.album);
    expect(updated.durationMs, track.durationMs);
    expect(updated.trackNumber, track.trackNumber);
    expect(updated.favorite, track.favorite);
    expect(updated.artworkPath, track.artworkPath);
    expect(updated.importOrder, track.importOrder);
    expect(updated.mediaUri, track.mediaUri);
    expect(updated.sourceFolder, track.sourceFolder);
    expect(updated.fileName, track.fileName);
    expect(updated.albumArtist, track.albumArtist);
    expect(updated.genre, track.genre);
    expect(updated.available, track.available);
  });

}

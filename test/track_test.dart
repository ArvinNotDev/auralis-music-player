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
}

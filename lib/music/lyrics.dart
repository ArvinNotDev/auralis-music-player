import 'dart:convert';
import 'dart:io';

class LyricsRecord {
  const LyricsRecord({
    required this.trackId,
    required this.plain,
    required this.synced,
    required this.source,
    required this.updatedAt,
  });

  final String trackId;
  final String plain;
  final String synced;
  final String source;
  final int updatedAt;

  bool get isEmpty => plain.trim().isEmpty && synced.trim().isEmpty;

  factory LyricsRecord.fromMap(Map<String, Object?> row) => LyricsRecord(
    trackId: row['track_id']! as String,
    plain: row['plain_lyrics'] as String? ?? '',
    synced: row['synced_lyrics'] as String? ?? '',
    source: row['source'] as String? ?? 'manual',
    updatedAt: row['updated_at'] as int? ?? 0,
  );
}

class TimedLyricLine {
  const TimedLyricLine(this.at, this.text);
  final Duration at;
  final String text;
}

List<TimedLyricLine> parseLrc(String source) {
  final lines = <TimedLyricLine>[];
  final offsetMatch = RegExp(
    r'^\s*\[offset:\s*([+-]?\d+)\s*\][ \t\r]*$',
    caseSensitive: false,
    multiLine: true,
  ).firstMatch(source);
  final offset = int.tryParse(offsetMatch?[1] ?? '') ?? 0;
  final timestamp = RegExp(r'\[(\d{1,4}):([0-5]\d)(?:[.:](\d{1,3}))?\]');
  for (final raw in source.split(RegExp(r'\r\n?|\n'))) {
    final stamps = timestamp.allMatches(raw).toList(growable: false);
    if (stamps.isEmpty) continue;
    final text = raw.replaceAll(timestamp, '').trim();
    for (final match in stamps) {
      final fraction = match[3] ?? '0';
      final millis = switch (fraction.length) {
        1 => int.parse(fraction) * 100,
        2 => int.parse(fraction) * 10,
        _ => int.parse(fraction),
      };
      final total =
          ((int.parse(match[1]!) * 60 + int.parse(match[2]!)) * 1000 +
                  millis +
                  offset.clamp(-(1 << 31), 1 << 31))
              .clamp(0, 1 << 53)
              .toInt();
      lines.add(TimedLyricLine(Duration(milliseconds: total), text));
    }
  }
  lines.sort((a, b) => a.at.compareTo(b.at));
  return lines;
}

class LyricsLookup {
  static final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..userAgent = 'Auralis/1.0 (Android local music player)';

  static Future<LyricsRecord?> find({
    required String trackId,
    required String title,
    required String artist,
    required String album,
    required Duration duration,
  }) async {
    final knownArtist = artist.trim() == 'Unknown artist' ? '' : artist.trim();
    final knownAlbum = album.trim() == 'Unknown album' ? '' : album.trim();
    if (title.trim().isEmpty) return null;
    if (knownArtist.isNotEmpty && duration > Duration.zero) {
      final exact = await _fetch(
        Uri.https('lrclib.net', '/api/get', {
          'track_name': title.trim(),
          'artist_name': knownArtist,
          if (knownAlbum.isNotEmpty) 'album_name': knownAlbum,
          'duration': duration.inSeconds.toString(),
        }),
      );
      final direct = _fromJson(exact, trackId);
      if (direct != null) return direct;
    }

    final search = await _fetch(
      Uri.https('lrclib.net', '/api/search', {
        'track_name': title.trim(),
        if (knownArtist.isNotEmpty) 'artist_name': knownArtist,
      }),
    );
    if (search is! List) return null;
    String norm(Object? value) =>
        value is String ? value.trim().toLowerCase() : '';
    num distance(Map<String, dynamic> entry) {
      final seconds = entry['duration'];
      return seconds is num && duration > Duration.zero
          ? (seconds - duration.inSeconds).abs()
          : double.infinity;
    }

    final candidates = search.whereType<Map<String, dynamic>>().where((entry) {
      if (norm(entry['trackName']) != norm(title)) return false;
      if (knownArtist.isNotEmpty &&
          norm(entry['artistName']) != norm(knownArtist))
        return false;
      if (knownArtist.isEmpty && knownAlbum.isEmpty) return false;
      if (knownArtist.isEmpty && norm(entry['albumName']) != norm(knownAlbum))
        return false;
      return duration <= Duration.zero || distance(entry) <= 8;
    }).toList();
    candidates.sort((a, b) {
      if (knownAlbum.isNotEmpty) {
        final albumA = norm(a['albumName']) == norm(knownAlbum) ? 0 : 1;
        final albumB = norm(b['albumName']) == norm(knownAlbum) ? 0 : 1;
        if (albumA != albumB) return albumA - albumB;
      }
      return distance(a).compareTo(distance(b));
    });
    for (final candidate in candidates) {
      final result = _fromJson(candidate, trackId);
      if (result != null) return result;
    }
    return null;
  }

  static Future<Object?> _fetch(Uri uri) async {
    final request = await _client
        .getUrl(uri)
        .timeout(const Duration(seconds: 10));
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(
      const Duration(seconds: 12),
      onTimeout: () {
        request.abort();
        throw const HttpException('Lyrics service timed out.');
      },
    );
    if (response.statusCode != HttpStatus.ok) {
      await response.listen(null).cancel();
      if (response.statusCode == HttpStatus.notFound) return null;
      throw HttpException('Lyrics service returned ${response.statusCode}.');
    }
    const limit = 2 * 1024 * 1024;
    final bytes = <int>[];
    await for (final chunk in response.timeout(const Duration(seconds: 10))) {
      if (chunk.length > limit - bytes.length) {
        throw const FormatException('Lyrics response is too large.');
      }
      bytes.addAll(chunk);
    }
    return jsonDecode(utf8.decode(bytes));
  }

  static LyricsRecord? _fromJson(Object? data, String trackId) {
    if (data is! Map<String, dynamic>) return null;
    final synced = data['syncedLyrics'] is String
        ? data['syncedLyrics'] as String
        : '';
    final plain = data['plainLyrics'] is String
        ? data['plainLyrics'] as String
        : '';
    if (synced.trim().isEmpty && plain.trim().isEmpty) return null;
    return LyricsRecord(
      trackId: trackId,
      plain: plain,
      synced: synced,
      source: 'LRCLIB',
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }
}

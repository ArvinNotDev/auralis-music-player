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
    r'^\[offset:([+-]?\d+)\]\s*$',
    caseSensitive: false,
    multiLine: true,
  ).firstMatch(source);
  final offset = offsetMatch == null ? 0 : int.parse(offsetMatch[1]!);
  final timestamp = RegExp(r'\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]');
  for (final raw in source.split(RegExp(r'\r?\n'))) {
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
                  offset)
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
    final query = <String, String>{
      'track_name': title.trim(),
      'artist_name': artist.trim(),
      if (album.trim().isNotEmpty && album != 'Unknown album')
        'album_name': album.trim(),
      if (duration > Duration.zero) 'duration': duration.inSeconds.toString(),
    };
    final exact = await _fetch(Uri.https('lrclib.net', '/api/get', query));
    final direct = _fromJson(exact, trackId);
    if (direct != null) return direct;

    final search = await _fetch(
      Uri.https('lrclib.net', '/api/search', {
        'q': [
          title,
          artist,
          album,
        ].where((part) => part.trim().isNotEmpty).join(' '),
      }),
    );
    if (search is! List) return null;
    String norm(Object? value) => (value as String? ?? '').trim().toLowerCase();
    final candidates = search.whereType<Map<String, dynamic>>().where((entry) {
      return norm(entry['trackName']) == norm(title) &&
          norm(entry['artistName']) == norm(artist);
    }).toList();
    candidates.sort((a, b) {
      final albumA = norm(a['albumName']) == norm(album) ? 0 : 1;
      final albumB = norm(b['albumName']) == norm(album) ? 0 : 1;
      if (albumA != albumB) return albumA - albumB;
      final expected = duration.inSeconds;
      final durationA = (a['duration'] as num?)?.round() ?? 0;
      final durationB = (b['duration'] as num?)?.round() ?? 0;
      return (durationA - expected).abs().compareTo(
        (durationB - expected).abs(),
      );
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
    final response = await request.close().timeout(const Duration(seconds: 12));
    if (response.statusCode == HttpStatus.notFound) {
      await response.drain<void>();
      return null;
    }
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw HttpException('Lyrics service returned ${response.statusCode}.');
    }
    final body = await utf8.decoder.bind(response).join();
    return jsonDecode(body);
  }

  static LyricsRecord? _fromJson(Object? data, String trackId) {
    if (data is! Map<String, dynamic>) return null;
    final synced = data['syncedLyrics'] as String? ?? '';
    final plain = data['plainLyrics'] as String? ?? '';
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

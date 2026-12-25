import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'lyrics.dart';
import 'track.dart';

const mediaChannel = MethodChannel('dev.auralis.music/discovery');

class LibraryStore {
  LibraryStore._(this._db);
  final Database _db;
  bool mediaAccess = false;
  final _albumArt = <(String, int), String?>{};
  String get _visible => mediaAccess
      ? "(available = 1 OR (path NOT LIKE 'content:%' AND path NOT LIKE 'retired:%' AND (source_path IS NULL OR source_path != path))) AND path NOT LIKE 'backup:%'"
      : "path NOT LIKE 'content:%' AND path NOT LIKE 'retired:%' AND path NOT LIKE 'backup:%'";
  static const _extensions = {
    '.mp3',
    '.flac',
    '.wav',
    '.m4a',
    '.aac',
    '.ogg',
    '.opus',
    '.wma',
  };

  static Future<LibraryStore> open() async {
    final dir = await getApplicationSupportDirectory();
    final db = await openDatabase(
      p.join(dir.path, 'auralis_library.db'),
      version: 6,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await db.execute('''CREATE TABLE tracks(
          id TEXT PRIMARY KEY, path TEXT NOT NULL UNIQUE, title TEXT NOT NULL,
          artist TEXT NOT NULL, album TEXT NOT NULL, duration_ms INTEGER NOT NULL,
          track_number INTEGER, favorite INTEGER NOT NULL DEFAULT 0,
          play_count INTEGER NOT NULL DEFAULT 0, play_score REAL NOT NULL DEFAULT 0,
          artwork_path TEXT,
          artwork_checked INTEGER NOT NULL DEFAULT 0)''');
        await db.execute(
          '''CREATE TABLE playlists(
          id TEXT PRIMARY KEY, name TEXT NOT NULL, created_at INTEGER NOT NULL)''',
        );
        await db.execute('''CREATE TABLE playlist_tracks(
          playlist_id TEXT NOT NULL, track_id TEXT NOT NULL, position INTEGER NOT NULL,
          PRIMARY KEY(playlist_id, track_id),
          FOREIGN KEY(playlist_id) REFERENCES playlists(id) ON DELETE CASCADE,
          FOREIGN KEY(track_id) REFERENCES tracks(id) ON DELETE CASCADE)''');
        await _installMediaIndex(db);
        await _createLyricsTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE tracks ADD COLUMN artwork_path TEXT');
        }
        if (oldVersion < 3) await _installMediaIndex(db);
        if (oldVersion < 4) await _createLyricsTable(db);
        if (oldVersion < 5) {
          await db.execute(
            'ALTER TABLE tracks ADD COLUMN artwork_checked INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 6) {
          await db.execute(
            'ALTER TABLE tracks ADD COLUMN play_score REAL NOT NULL DEFAULT 0',
          );
          // Historical play counts only prove that playback started. Preserve
          // each as one first-milestone credit instead of assuming full listens.
          await db.execute('UPDATE tracks SET play_score = play_count * 0.1');
        }
      },
    );
    return LibraryStore._(db);
  }

  static Future<void> _createLyricsTable(DatabaseExecutor db) =>
      db.execute('''CREATE TABLE lyrics(
      track_id TEXT PRIMARY KEY, plain_lyrics TEXT NOT NULL DEFAULT '',
      synced_lyrics TEXT NOT NULL DEFAULT '', source TEXT NOT NULL,
      updated_at INTEGER NOT NULL,
      FOREIGN KEY(track_id) REFERENCES tracks(id) ON DELETE CASCADE)''');

  static Future<void> _installMediaIndex(Database db) async {
    for (final column in [
      'media_uri TEXT',
      'media_volume TEXT',
      'media_signature TEXT',
      'source_path TEXT',
      'file_name TEXT',
      'folder TEXT',
      'album_artist TEXT',
      'genre TEXT',
      'media_size INTEGER',
      'available INTEGER NOT NULL DEFAULT 1',
      'media_seen INTEGER',
    ]) {
      await db.execute('ALTER TABLE tracks ADD COLUMN $column');
    }
    await db.execute(
      'CREATE UNIQUE INDEX tracks_media_uri ON tracks(media_uri)',
    );
    await db.execute(
      'CREATE INDEX tracks_media_volume ON tracks(media_volume)',
    );
    await db.execute('CREATE INDEX tracks_source_path ON tracks(source_path)');
    await db.execute(
      'CREATE INDEX tracks_match_title ON tracks(title COLLATE NOCASE)',
    );
    await db.execute(
      'CREATE INDEX tracks_match_file ON tracks(file_name COLLATE NOCASE)',
    );
    await db.execute('''CREATE TABLE media_sync(volume TEXT PRIMARY KEY,
      version TEXT NOT NULL, generation INTEGER, checked INTEGER NOT NULL,
      attached INTEGER NOT NULL DEFAULT 1)''');
  }

  Track _decode(Map<String, Object?> row) =>
      Track.fromMap(row, useMedia: mediaAccess);

  Future<String> deviceArtworkDirectory() async {
    _albumArt.clear();
    return p.join(
      (await getApplicationSupportDirectory()).path,
      'media-artwork',
    );
  }

  Future<Map<String, Object?>?> scanState(String volume) async =>
      (await _db.query(
        'media_sync',
        where: 'volume = ?',
        whereArgs: [volume],
        limit: 1,
      )).firstOrNull;

  Future<int> indexedMediaCount() async =>
      Sqflite.firstIntValue(
        await _db.rawQuery(
          'SELECT COUNT(*) FROM tracks WHERE media_uri IS NOT NULL AND available = 1',
        ),
      ) ??
      0;

  Future<int> pendingArtworkCount() async =>
      Sqflite.firstIntValue(
        await _db.rawQuery(
          'SELECT COUNT(*) FROM tracks WHERE media_uri IS NOT NULL AND available = 1 AND artwork_checked = 0',
        ),
      ) ??
      0;

  Future<int> hideDetachedVolumes(Iterable<String> names) =>
      _db.transaction((txn) async {
        final keep = names.toList();
        final marks = List.filled(keep.length, '?').join(',');
        final missing = keep.isEmpty ? '1 = 1' : 'volume NOT IN ($marks)';
        await txn.update(
          'media_sync',
          {'attached': 0},
          where: missing,
          whereArgs: keep,
        );
        return txn.update(
          'tracks',
          {'available': 0},
          where: keep.isEmpty
              ? 'media_volume IS NOT NULL AND available = 1'
              : 'media_volume NOT IN ($marks) AND available = 1',
          whereArgs: keep,
        );
      });

  Future<bool> markMediaMissing(String uri) async =>
      await _db.update(
        'tracks',
        {'available': 0},
        where: 'media_uri = ? AND available = 1',
        whereArgs: [uri],
      ) > 0;

  Future<void> saveMediaVolumeCheckpoint(
    String volume,
    Map<String, Object?> info,
  ) => _db.update(
    'media_sync',
    {
      'version': info['version'],
      'generation': info['generation'],
      'attached': 1,
    },
    where: 'volume = ?',
    whereArgs: [volume],
  );

  Future<void> markMediaSeen(
    String volume,
    Iterable<String> uris,
    int token,
  ) async {
    final list = uris.toList();
    if (list.isEmpty) return;
    await _db.update(
      'tracks',
      {'media_seen': token},
      where:
          'media_volume = ? AND media_uri IN (${List.filled(list.length, '?').join(',')})',
      whereArgs: [volume, ...list],
    );
  }

  Future<void> finishMediaVolume(
    String volume,
    int token,
    Map<String, Object?> info,
    int checked,
  ) => _db.transaction((txn) async {
    await txn.rawUpdate(
      '''UPDATE tracks SET available = CASE WHEN media_seen = ? THEN 1 ELSE 0 END
        WHERE media_volume = ? AND media_uri IS NOT NULL AND
        available != CASE WHEN media_seen = ? THEN 1 ELSE 0 END''',
      [token, volume, token],
    );
    await txn.insert('media_sync', {
      'volume': volume,
      'version': info['version'],
      'generation': info['generation'],
      'checked': checked,
      'attached': 1,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  });

  static Future<bool> _sameFile(String uri, String path, Object? size) async {
    if (!Platform.isAndroid || size == null) return false;
    try {
      return await mediaChannel.invokeMethod<bool>('sameFile', {
            'uri': uri,
            'path': path,
            'size': size,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static String _canonical(String path) => p
      .normalize(path)
      .replaceFirst(
        RegExp(r'^(/sdcard|/storage/self/primary)(?=/|$)'),
        '/storage/emulated/0',
      );

  Future<({int added, bool changed})> indexMediaPage(
    String volume,
    String version,
    List<Map<String, Object?>> rows,
    String directory,
  ) async {
    var added = 0;
    var changed = false;
    for (final row in rows) {
      final uri = row['uri'] as String?;
      if (uri == null) continue;
      final rawPath = row['source'] as String?;
      final source = rawPath == null || !rawPath.startsWith('/')
          ? null
          : _canonical(rawPath);
      final name = row['name'] as String?;
      final title =
          _clean(row['title'] as String?) ??
          p.basenameWithoutExtension(name ?? rawPath ?? '${row['key']}');
      final artist = _clean(row['artist'] as String?) ?? 'Unknown artist';
      final album = _clean(row['album'] as String?) ?? 'Unknown album';
      final folder = row['folder'] as String?;
      final signature = [
        version,
        row['generation'],
        row['modified'],
        row['size'],
        source,
        name,
        title,
        artist,
        album,
        folder,
        row['albumArtist'],
        row['genre'],
        row['duration'],
        row['track'],
      ].toString();
      final existing = (await _db.query(
        'tracks',
        where: 'media_uri = ?',
        whereArgs: [uri],
        limit: 1,
      )).firstOrNull;
      final existingArtwork = existing?['artwork_path'] as String?;
      final existingArtworkUsable = existingArtwork != null &&
          await File(existingArtwork).exists();
      // A failed artwork lookup must remain retryable. Older versions marked
      // every MediaStore row as checked, including rows where extraction
      // returned null, which permanently hid artwork added or made readable
      // later (and prevented recovery of those existing library entries).
      if (existing?['media_signature'] == signature &&
          existing?['artwork_checked'] == 1 &&
          existingArtworkUsable) {
        continue;
      }
      // An ID may be reused after MediaStore rebuilds. Never move user data
      // to a different known source path solely because the URI is the same.
      final reused =
          existing != null &&
          existing['source_path'] != null &&
          source != null &&
          existing['source_path'] != source &&
          (existing['available'] != 1 ||
              !(existing['media_signature'] as String? ?? '').startsWith(
                '[$version,',
              ));
      var match = reused ? null : existing;
      if (match == null && source != null) {
        final primaryAlias = source.startsWith('/storage/emulated/0/')
            ? source.replaceFirst('/storage/emulated/0', '/sdcard')
            : source;
        match = (await _db.query(
          'tracks',
          where: '(path = ? OR path = ? OR source_path = ?) AND (media_uri IS NULL OR available = 0)',
          whereArgs: [source, primaryAlias, source],
          orderBy: 'available DESC, rowid ASC',
          limit: 1,
        )).firstOrNull;
      }
      if (match == null) {
        final duration = row['duration'] as int? ?? 0;
        final candidates = await _db.query(
          'tracks',
          where: "media_uri IS NULL AND path NOT LIKE 'retired:%' AND ((title = ? COLLATE NOCASE AND duration_ms BETWEEN ? AND ?) OR file_name = ? COLLATE NOCASE)",
          whereArgs: [title, duration - 1500, duration + 1500, name ?? ''],
        );
        for (final candidate in candidates) {
          if (await _sameFile(uri, candidate['path']! as String, row['size'])) {
            match = candidate;
            break;
          }
        }
      }
      String? art;
      final albumKey = row['albumKey'] as int?;
      final key = albumKey == null || album == 'Unknown album'
          ? null
          : (volume, albumKey);
      if (key != null && _albumArt.containsKey(key)) {
        art = _albumArt[key];
      } else {
        try {
          art = await mediaChannel.invokeMethod<String>('artwork', {
            'uri': uri,
            'directory': directory,
            'modified': row['modified'],
            'generation': row['generation'],
            'version': version,
          });
        } on PlatformException {
          /* Artwork is optional. */
        }
        if (key != null) {
          if (_albumArt.length >= 256) _albumArt.remove(_albumArt.keys.first);
          _albumArt[key] = art;
        }
      }
      final matched = match;
      final retainedArtwork = art ?? matched?['artwork_path'] as String?;
      final hasArtwork = retainedArtwork != null &&
          await File(retainedArtwork).exists();
      final inserted = await _db.transaction((txn) async {
        if (reused) {
          final previous = existing;
          await txn.update(
            'tracks',
            {
              'media_uri': null,
              'media_volume': null,
              'available': 0,
              if ((previous['path']! as String).startsWith('content:'))
                'path': 'retired:${previous['id']}',
            },
            where: 'id = ?',
            whereArgs: [previous['id']],
          );
        }
        final data = <String, Object?>{
          'media_uri': uri,
          'media_volume': volume,
          'media_signature': signature,
          'source_path': source,
          'file_name': name,
          'folder': folder,
          'media_size': row['size'],
          'available': 1,
          'artwork_checked': hasArtwork ? 1 : 0,
          'title': title,
          'artist': row['artist'] ?? matched?['artist'] ?? artist,
          'album': row['album'] ?? matched?['album'] ?? album,
          'duration_ms': (row['duration'] as int? ?? 0) > 0
              ? row['duration']
              : matched?['duration_ms'] ?? 0,
          'track_number': row['track'] ?? matched?['track_number'],
          'album_artist': row['albumArtist'] ?? matched?['album_artist'],
          'genre': row['genre'] ?? matched?['genre'],
          'artwork_path': art ?? matched?['artwork_path'],
        };
        if (matched != null) {
          await txn.update(
            'tracks',
            data,
            where: 'id = ?',
            whereArgs: [matched['id']],
          );
          return false;
        }
        await txn.insert('tracks', {
          ...data,
          'id': '$uri@${DateTime.now().microsecondsSinceEpoch}',
          'path': uri,
        });
        return true;
      });
      changed = true;
      if (inserted) added++;
    }
    return (added: added, changed: changed);
  }

  Future<List<Track>> tracks() async {
    final rows = await _db.query(
      'tracks',
      columns: ['*', 'rowid AS import_order'],
      where: _visible,
      orderBy: 'title COLLATE NOCASE',
    );
    return rows.map(_decode).toList();
  }

  Future<List<Track>> favorites() async {
    final rows = await _db.query(
      'tracks',
      where: 'favorite = 1 AND ($_visible)',
      orderBy: 'title COLLATE NOCASE',
    );
    return rows.map(_decode).toList();
  }

  Future<int> importPaths(Iterable<String> paths) async {
    final seen = <String>{};
    final candidates = <String>[];
    for (final path in paths) {
      final normalized = p.normalize(path);
      if (seen.add(normalized) &&
          _extensions.contains(p.extension(path).toLowerCase())) {
        candidates.add(path);
      }
    }
    if (candidates.isEmpty) return 0;

    final appSupport = await getApplicationSupportDirectory();
    final artworkDir = Directory(p.join(appSupport.path, 'artwork'));
    await artworkDir.create(recursive: true);
    final artworkDirectoryPath = artworkDir.path;
    var imported = 0;
    const batchSize = 48;

    for (var offset = 0; offset < candidates.length; offset += batchSize) {
      final batch = candidates.skip(offset).take(batchSize).toList(
        growable: false,
      );
      final existingFiles = <String>[];
      for (final path in batch) {
        try {
          if (await File(path).exists()) existingFiles.add(path);
        } on FileSystemException {
          // A file can disappear while a folder import is in progress.
        }
      }
      if (existingFiles.isEmpty) continue;

      final metadata = await Isolate.run(
        () => _readMetadataBatch(existingFiles, artworkDirectoryPath),
      );
      if (metadata.isEmpty) continue;

      final existingSources = <String>{};
      if (mediaAccess) {
        final canonicalPaths = existingFiles.map(_canonical).toSet().toList();
        final rows = await _db.query(
          'tracks',
          columns: ['source_path'],
          where:
              'available = 1 AND source_path IN (${List.filled(canonicalPaths.length, '?').join(',')})',
          whereArgs: canonicalPaths,
        );
        existingSources.addAll(
          rows.map((row) => row['source_path'] as String? ?? ''),
        );
      }

      final pending = <Map<String, Object?>>[];
      for (final data in metadata) {
        final path = data['path']! as String;
        if (mediaAccess && existingSources.contains(_canonical(path))) {
          continue;
        }

        if (mediaAccess) {
          final duration = data['duration_ms'] as int? ?? 0;
          final mediaCandidates = await _db.query(
            'tracks',
            columns: ['media_uri', 'media_size'],
            where:
                'media_uri IS NOT NULL AND available = 1 AND ((title = ? COLLATE NOCASE AND duration_ms BETWEEN ? AND ?) OR file_name = ? COLLATE NOCASE)',
            whereArgs: [
              data['title'],
              duration - 1500,
              duration + 1500,
              p.basename(path),
            ],
          );
          var matched = false;
          for (final candidate in mediaCandidates) {
            if (await _sameFile(
              candidate['media_uri']! as String,
              path,
              candidate['media_size'],
            )) {
              matched = true;
              break;
            }
          }
          if (matched) continue;
        }
        pending.add(data);
      }

      if (pending.isEmpty) continue;
      await _db.transaction((txn) async {
        for (final data in pending) {
          await txn.insert(
            'tracks',
            data,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          if (Sqflite.firstIntValue(await txn.rawQuery('SELECT changes()')) ==
              1) {
            imported++;
          }
        }
      });
    }
    return imported;
  }

  static List<Map<String, Object?>> _readMetadataBatch(
    List<String> paths,
    String artworkDirectory,
  ) {
    final result = <Map<String, Object?>>[];
    for (final path in paths) {
      try {
        result.add(_readMetadata(path, artworkDirectory));
      } on Object {
        // Skip invalid files without stopping the current batch.
      }
    }
    return result;
  }

  static Map<String, Object?> _readMetadata(
    String path,
    String artworkDirectory,
  ) {
    final file = File(path);
    final meta = readMetadata(file, getImage: true);
    final base = p.basenameWithoutExtension(path);
    final picture = meta.pictures.firstOrNull;
    String? artworkPath;
    if (picture != null && picture.bytes.length <= 12 * 1024 * 1024) {
      final extension = switch (picture.mimetype.toLowerCase()) {
        'image/png' => '.png',
        'image/webp' => '.webp',
        _ => '.jpg',
      };
      final digest = file.path.toLowerCase().codeUnits.fold<int>(
        17,
        (value, codeUnit) => (value * 31 + codeUnit) & 0x7fffffff,
      );
      artworkPath = p.join(artworkDirectory, '$digest$extension');
      File(artworkPath).writeAsBytesSync(picture.bytes, flush: true);
    }
    return {
      'id': path,
      'path': path,
      'file_name': p.basename(path),
      'folder': p.dirname(path),
      'title': _clean(meta.title) ?? base,
      'artist': _clean(meta.artist) ?? 'Unknown artist',
      'album': _clean(meta.album) ?? 'Unknown album',
      'duration_ms': meta.duration?.inMilliseconds ?? 0,
      'track_number': meta.trackNumber,
      'favorite': 0,
      'play_count': 0,
      'play_score': 0.0,
      'artwork_path': artworkPath,
    };
  }

  static String? _clean(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  Future<void> updateTrackMetadata({
    required String trackId,
    required String title,
    required String artist,
    required String album,
    String? albumArtist,
    String? genre,
    int? trackNumber,
    String? artworkSourcePath,
  }) async {
    final cleanTitle = _clean(title);
    if (cleanTitle == null) {
      throw const FormatException('A track title is required.');
    }

    final changes = <String, Object?>{
      'title': cleanTitle,
      'artist': _clean(artist) ?? 'Unknown artist',
      'album': _clean(album) ?? 'Unknown album',
      'album_artist': _clean(albumArtist),
      'genre': _clean(genre),
      'track_number': trackNumber,
    };

    String? copiedArtwork;
    if (artworkSourcePath != null) {
      final source = File(artworkSourcePath);
      if (!await source.exists()) {
        throw const FileSystemException('The selected artwork is unavailable.');
      }
      final length = await source.length();
      if (length == 0 || length > 12 * 1024 * 1024) {
        throw const FormatException(
          'Artwork must be a valid image smaller than 12 MB.',
        );
      }
      final extension = p.extension(source.path).toLowerCase();
      if (!const {'.jpg', '.jpeg', '.png', '.webp'}.contains(extension)) {
        throw const FormatException(
          'Choose a JPG, PNG, or WebP image for the artwork.',
        );
      }

      final directory = Directory(
        p.join((await getApplicationSupportDirectory()).path, 'artwork'),
      );
      await directory.create(recursive: true);
      final fileName =
          'metadata_${trackId.hashCode.abs()}_${DateTime.now().microsecondsSinceEpoch}$extension';
      copiedArtwork = (await source.copy(p.join(directory.path, fileName))).path;
      changes['artwork_path'] = copiedArtwork;
      changes['artwork_checked'] = 1;
    }

    try {
      final updated = await _db.update(
        'tracks',
        changes,
        where: 'id = ?',
        whereArgs: [trackId],
      );
      if (updated == 0) {
        throw StateError('The selected track no longer exists in the library.');
      }
    } on Object {
      if (copiedArtwork != null) {
        try {
          await File(copiedArtwork).delete();
        } on FileSystemException {
          // Keep the original database state if temporary artwork cleanup fails.
        }
      }
      rethrow;
    }
  }

  Future<void> setFavorite(Track track, bool favorite) => _db.update(
    'tracks',
    {'favorite': favorite ? 1 : 0},
    where: 'id = ?',
    whereArgs: [track.id],
  );

  Future<void> setTracksFavorite(List<String> trackIds, bool favorite) =>
      _db.transaction((txn) async {
        for (final trackId in trackIds.toSet()) {
          await txn.update(
            'tracks',
            {'favorite': favorite ? 1 : 0},
            where: 'id = ?',
            whereArgs: [trackId],
          );
        }
      });

  Future<void> deleteTrack(String trackId) => deleteTracks([trackId]);

  Future<void> deleteTracks(List<String> trackIds) =>
      _db.transaction((txn) async {
        for (final trackId in trackIds.toSet()) {
          await txn.delete(
            'playlist_tracks',
            where: 'track_id = ?',
            whereArgs: [trackId],
          );
          await txn.delete(
            'lyrics',
            where: 'track_id = ?',
            whereArgs: [trackId],
          );
          await txn.delete('tracks', where: 'id = ?', whereArgs: [trackId]);
        }
      });

  Future<void> recordListeningMilestone(
    String trackId, {
    required bool counted,
  }) async {
    await _db.rawUpdate(
      'UPDATE tracks SET play_count = play_count + ?, play_score = play_score + 0.1 WHERE id = ?',
      [counted ? 1 : 0, trackId],
    );
  }

  Future<List<Map<String, Object?>>> playlists() =>
      _db.query('playlists', orderBy: 'name COLLATE NOCASE');

  Future<LyricsRecord?> lyrics(String trackId) async {
    final rows = await _db.query(
      'lyrics',
      where: 'track_id = ?',
      whereArgs: [trackId],
      limit: 1,
    );
    return rows.isEmpty ? null : LyricsRecord.fromMap(rows.first);
  }

  Future<void> saveLyrics(LyricsRecord value) => _db.insert('lyrics', {
    'track_id': value.trackId,
    'plain_lyrics': value.plain,
    'synced_lyrics': value.synced,
    'source': value.source,
    'updated_at': value.updatedAt,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteLyrics(String trackId) =>
      _db.delete('lyrics', where: 'track_id = ?', whereArgs: [trackId]);

  Future<Uint8List> exportBackup() async {
    final tracks = await _db.query(
      'tracks',
      columns: [
        'id',
        'title',
        'artist',
        'album',
        'duration_ms',
        'track_number',
        'favorite',
        'play_count',
        'play_score',
        'file_name',
        'album_artist',
        'genre',
        'available',
      ],
      orderBy: 'rowid',
    );
    final playlists = await _db.query('playlists', orderBy: 'created_at');
    final memberships = await _db.query(
      'playlist_tracks',
      orderBy: 'playlist_id, position',
    );
    final lyrics = await _db.query('lyrics', where: "source != 'not_found'");
    final tracksById = {for (final row in tracks) row['id']! as String: row};
    final membersByPlaylist = <String, List<String>>{};
    for (final row in memberships) {
      final playlistId = row['playlist_id']! as String;
      final trackId = row['track_id']! as String;
      if (tracksById.containsKey(trackId)) {
        (membersByPlaylist[playlistId] ??= []).add(trackId);
      }
    }
    final document = <String, Object?>{
      'format': 'auralis-library-backup',
      'version': 1,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'tracks': tracks,
      'playlists': [
        for (final playlist in playlists)
          {
            ...playlist,
            'tracks': membersByPlaylist[playlist['id']! as String] ?? const [],
          },
      ],
      'lyrics': lyrics,
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(document)));
  }

  static const maxBackupBytes = 64 * 1024 * 1024;

  Future<int> importBackup(Uint8List bytes) async {
    if (bytes.lengthInBytes > maxBackupBytes) {
      throw const FormatException('The backup file is too large.');
    }
    final decoded = await Isolate.run(() => _decodeBackup(bytes));
    return _db.transaction<int>((txn) async {
      final localTracks = await txn.query(
        'tracks',
        where: "available = 1 AND path NOT LIKE 'backup:%'",
        orderBy: 'rowid',
      );
      final usedLocalIds = <String>{};
      final trackIds = <String, String>{};
      for (final backup in decoded.tracks) {
        final oldId = backup['id']! as String;
        final local = _findBackupMatch(backup, localTracks, usedLocalIds);
        if (local != null) {
          final localId = local['id']! as String;
          usedLocalIds.add(localId);
          trackIds[oldId] = localId;
          final localCount = local['play_count'] as int? ?? 0;
          final backupCount = backup['play_count'] as int? ?? 0;
          final localScore =
              (local['play_score'] as num?)?.toDouble() ?? localCount * .1;
          final backupScore =
              (backup['play_score'] as num?)?.toDouble() ?? backupCount * .1;
          await txn.update(
            'tracks',
            {
              'favorite': (local['favorite'] == 1 || backup['favorite'] == 1)
                  ? 1
                  : 0,
              'play_count': localCount > backupCount ? localCount : backupCount,
              'play_score': localScore > backupScore ? localScore : backupScore,
            },
            where: 'id = ?',
            whereArgs: [localId],
          );
          continue;
        }

        final missingId = oldId.startsWith('backup:')
            ? oldId
            : 'backup:${base64Url.encode(utf8.encode(oldId))}';
        final row = {
          'id': missingId,
          'path': missingId,
          'title': _backupText(backup, 'title', 'Unknown title'),
          'artist': _backupText(backup, 'artist', 'Unknown artist'),
          'album': _backupText(backup, 'album', 'Unknown album'),
          'duration_ms': backup['duration_ms'] as int? ?? 0,
          'track_number': backup['track_number'] as int?,
          'favorite': (backup['favorite'] as int? ?? 0) == 1 ? 1 : 0,
          'play_count': backup['play_count'] as int? ?? 0,
          'play_score': (backup['play_score'] as num?)?.toDouble() ??
              (backup['play_count'] as int? ?? 0) * .1,
          'file_name': backup['file_name'] as String?,
          'album_artist': backup['album_artist'] as String?,
          'genre': backup['genre'] as String?,
          'available': 0,
          'artwork_checked': 1,
        };
        final previous = (await txn.query(
          'tracks',
          columns: ['favorite', 'play_count', 'play_score'],
          where: 'id = ? AND path = ?',
          whereArgs: [missingId, missingId],
        )).firstOrNull;
        if (previous == null) {
          await txn.insert('tracks', row);
        } else {
          final previousCount = previous['play_count']! as int;
          final incomingCount = row['play_count']! as int;
          final previousScore = (previous['play_score'] as num?)?.toDouble() ?? previousCount * .1;
          final incomingScore = (row['play_score'] as num?)?.toDouble() ?? incomingCount * .1;
          await txn.update(
            'tracks',
            {
              ...row,
              'favorite': previous['favorite'] == 1 || row['favorite'] == 1
                  ? 1
                  : 0,
              'play_count': previousCount > incomingCount
                  ? previousCount
                  : incomingCount,
              'play_score': previousScore > incomingScore
                  ? previousScore
                  : incomingScore,
            },
            where: 'id = ?',
            whereArgs: [missingId],
          );
        }
        trackIds[oldId] = missingId;
      }

      for (final playlist in decoded.playlists) {
        final id = playlist['id']! as String;
        await txn.insert('playlists', {
          'id': id,
          'name': (playlist['name']! as String).trim(),
          'created_at': playlist['created_at'] as int? ?? 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        final sourceTracks = playlist['tracks']! as List;
        for (var index = 0; index < sourceTracks.length; index++) {
          final mappedId = trackIds[sourceTracks[index]]!;
          await txn.insert('playlist_tracks', {
            'playlist_id': id,
            'track_id': mappedId,
            'position': index,
          });
        }
      }

      for (final lyric in decoded.lyrics) {
        final mappedId = trackIds[lyric['track_id']]!;
        await _mergeBackupLyrics(txn, mappedId, lyric);
      }
      return decoded.playlists.length;
    });
  }

  static ({
    List<Map<String, Object?>> tracks,
    List<Map<String, Object?>> playlists,
    List<Map<String, Object?>> lyrics,
  })
  _decodeBackup(Uint8List bytes) {
    final value = jsonDecode(utf8.decode(bytes));
    Never invalid() => throw const FormatException('Invalid Auralis backup.');
    if (value is! Map<String, dynamic> ||
        value['format'] != 'auralis-library-backup' ||
        value['version'] is! int ||
        value['version'] != 1)
      invalid();

    List<Map<String, Object?>> rows(Object? entries) {
      if (entries is! List) invalid();
      return [
        for (final entry in entries)
          if (entry is Map<String, Object?>) entry else invalid(),
      ];
    }

    bool nonempty(Object? value) => value is String && value.trim().isNotEmpty;
    bool number(Object? value) => value == null || (value is int && value >= 0);
    final tracks = rows(value['tracks']);
    final trackIds = <String>{};
    final storedIds = <String>{};
    for (final row in tracks) {
      final id = row['id'];
      if (id is! String || !nonempty(id) || !trackIds.add(id)) invalid();
      final storedId = id.startsWith('backup:')
          ? id
          : 'backup:${base64Url.encode(utf8.encode(id))}';
      if (!storedIds.add(storedId)) invalid();
      for (final key in [
        'title',
        'artist',
        'album',
        'file_name',
        'album_artist',
        'genre',
      ]) {
        if (row[key] != null && row[key] is! String) invalid();
      }
      for (final key in ['duration_ms', 'track_number', 'play_count']) {
        if (!number(row[key])) invalid();
      }
      final playScore = row['play_score'];
      if (playScore != null &&
          (playScore is! num || !playScore.isFinite || playScore < 0)) {
        invalid();
      }
      if (row['favorite'] != null &&
          row['favorite'] != 0 &&
          row['favorite'] != 1)
        invalid();
    }
    final playlists = rows(value['playlists']);
    final playlistIds = <String>{};
    for (final row in playlists) {
      final id = row['id'];
      final members = row['tracks'];
      if (id is! String ||
          !nonempty(id) ||
          !playlistIds.add(id) ||
          !nonempty(row['name']) ||
          !number(row['created_at']) ||
          members is! List)
        invalid();
      final unique = <String>{};
      for (final member in members) {
        if (member is! String ||
            !trackIds.contains(member) ||
            !unique.add(member))
          invalid();
      }
    }
    final lyrics = rows(value['lyrics'] ?? const []);
    final lyricIds = <String>{};
    for (final row in lyrics) {
      final id = row['track_id'];
      final source = row['source'];
      if (id is! String ||
          !trackIds.contains(id) ||
          !lyricIds.add(id) ||
          !number(row['updated_at']) ||
          (source != null && source != 'manual' && source != 'LRCLIB'))
        invalid();
      for (final key in ['plain_lyrics', 'synced_lyrics']) {
        if (row[key] != null && row[key] is! String) invalid();
      }
    }
    return (tracks: tracks, playlists: playlists, lyrics: lyrics);
  }

  static Future<void> _mergeBackupLyrics(
    Transaction txn,
    String trackId,
    Map<String, Object?> incoming,
  ) async {
    final plain = incoming['plain_lyrics'] as String? ?? '';
    final synced = incoming['synced_lyrics'] as String? ?? '';
    if (plain.trim().isEmpty && synced.trim().isEmpty) return;
    final updatedAt = incoming['updated_at'] as int? ?? 0;
    final source = incoming['source'] as String? ?? 'manual';
    final current = (await txn.query(
      'lyrics',
      columns: ['source', 'updated_at'],
      where: 'track_id = ?',
      whereArgs: [trackId],
    )).firstOrNull;
    if (current != null && current['source'] != 'not_found') {
      if (current['source'] == 'manual' && source != 'manual') return;
      if (current['source'] == source &&
          (current['updated_at']! as int) >= updatedAt)
        return;
    }
    await txn.insert('lyrics', {
      'track_id': trackId,
      'plain_lyrics': plain,
      'synced_lyrics': synced,
      'source': source,
      'updated_at': updatedAt,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static String _backupText(
    Map<String, Object?> row,
    String key,
    String fallback,
  ) => (row[key] as String?)?.trim().isNotEmpty == true
      ? (row[key] as String).trim()
      : fallback;

  static Map<String, Object?>? _findBackupMatch(
    Map<String, Object?> backup,
    List<Map<String, Object?>> localTracks,
    Set<String> used,
  ) {
    final id = backup['id']?.toString();
    for (final local in localTracks) {
      if (local['id'] == id && !used.contains(id)) return local;
    }
    String norm(Object? value) => (value as String? ?? '').trim().toLowerCase();
    final title = norm(backup['title']);
    final artist = norm(backup['artist']);
    final album = norm(backup['album']);
    final duration = backup['duration_ms'] as int? ?? 0;
    final filename = norm(backup['file_name']);
    for (final local in localTracks) {
      final localId = local['id']! as String;
      if (used.contains(localId)) continue;
      final localDuration = local['duration_ms'] as int? ?? 0;
      final durationMatches =
          duration <= 0 ||
          localDuration <= 0 ||
          (duration - localDuration).abs() <= 5000;
      final metadataMatches =
          norm(local['title']) == title &&
          norm(local['artist']) == artist &&
          norm(local['album']) == album;
      final fileMatches =
          filename.isNotEmpty && norm(local['file_name']) == filename;
      if (durationMatches && (metadataMatches || fileMatches)) return local;
    }
    return null;
  }

  Future<int> reconcileBackupTracks() async => _db.transaction<int>((
    txn,
  ) async {
    final missing = await txn.query(
      'tracks',
      where: "path LIKE 'backup:%'",
      orderBy: 'rowid',
    );
    if (missing.isEmpty) return 0;
    final local = await txn.query(
      'tracks',
      where: "available = 1 AND path NOT LIKE 'backup:%'",
      orderBy: 'rowid',
    );
    final used = <String>{};
    var restored = 0;
    for (final placeholder in missing) {
      final match = _findBackupMatch(placeholder, local, used);
      if (match == null) continue;
      final placeholderId = placeholder['id']! as String;
      final localId = match['id']! as String;
      used.add(localId);
      final favorite = placeholder['favorite'] == 1 || match['favorite'] == 1;
      final backupCount = placeholder['play_count'] as int? ?? 0;
      final localCount = match['play_count'] as int? ?? 0;
      final backupScore =
          (placeholder['play_score'] as num?)?.toDouble() ?? backupCount * .1;
      final localScore =
          (match['play_score'] as num?)?.toDouble() ?? localCount * .1;
      await txn.update(
        'tracks',
        {
          'favorite': favorite ? 1 : 0,
          'play_count': backupCount > localCount ? backupCount : localCount,
          'play_score': backupScore > localScore ? backupScore : localScore,
        },
        where: 'id = ?',
        whereArgs: [localId],
      );
      final rows = await txn.query(
        'playlist_tracks',
        where: 'track_id = ?',
        whereArgs: [placeholderId],
      );
      for (final row in rows) {
        await txn.insert('playlist_tracks', {
          'playlist_id': row['playlist_id'],
          'track_id': localId,
          'position': row['position'],
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      final oldLyrics = await txn.query(
        'lyrics',
        where: 'track_id = ?',
        whereArgs: [placeholderId],
      );
      if (oldLyrics.isNotEmpty) {
        await _mergeBackupLyrics(txn, localId, oldLyrics.first);
      }
      await txn.delete('tracks', where: 'id = ?', whereArgs: [placeholderId]);
      restored++;
    }
    return restored;
  });

  Future<void> createPlaylist(String id, String name) =>
      _db.insert('playlists', {
        'id': id,
        'name': name.trim(),
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });

  Future<void> renamePlaylist(String playlistId, String name) => _db.update(
    'playlists',
    {'name': name.trim()},
    where: 'id = ?',
    whereArgs: [playlistId],
  );

  Future<void> deletePlaylist(String playlistId) =>
      _db.delete('playlists', where: 'id = ?', whereArgs: [playlistId]);

  Future<void> addToPlaylist(String playlistId, Track track) async {
    final count =
        Sqflite.firstIntValue(
          await _db.rawQuery(
            'SELECT COUNT(*) FROM playlist_tracks WHERE playlist_id = ?',
            [playlistId],
          ),
        ) ??
        0;
    await _db.insert('playlist_tracks', {
      'playlist_id': playlistId,
      'track_id': track.id,
      'position': count,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> addTracksToPlaylist(
    String playlistId,
    List<Track> tracks,
  ) => _db.transaction((txn) async {
    final count = Sqflite.firstIntValue(
          await txn.rawQuery(
            'SELECT COUNT(*) FROM playlist_tracks WHERE playlist_id = ?',
            [playlistId],
          ),
        ) ??
        0;
    var position = count;
    for (final track in tracks) {
      final inserted = await txn.insert(
        'playlist_tracks',
        {
          'playlist_id': playlistId,
          'track_id': track.id,
          'position': position,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      if (inserted > 0) position++;
    }
  });

  Future<Map<String, List<Track>>> playlistPreviews() async {
    final rows = await _db.rawQuery('''SELECT playlist_tracks.playlist_id,
      tracks.* FROM playlist_tracks JOIN tracks ON tracks.id = playlist_tracks.track_id
      WHERE (($_visible) OR tracks.path LIKE 'backup:%')
      ORDER BY playlist_tracks.playlist_id, playlist_tracks.position''');
    final result = <String, List<Track>>{};
    for (final row in rows) {
      (result[row['playlist_id']! as String] ??= []).add(_decode(row));
    }
    return result;
  }

  Future<List<Track>> playlistTracks(String playlistId) async {
    final rows = await _db.rawQuery(
      '''SELECT tracks.* FROM tracks
      JOIN playlist_tracks ON tracks.id = playlist_tracks.track_id
      WHERE playlist_tracks.playlist_id = ? AND (($_visible) OR tracks.path LIKE 'backup:%')
      ORDER BY playlist_tracks.position''',
      [playlistId],
    );
    return rows.map(_decode).toList();
  }

  Future<void> removeFromPlaylist(String playlistId, String trackId) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'playlist_tracks',
        where: 'playlist_id = ? AND track_id = ?',
        whereArgs: [playlistId, trackId],
      );
      final remaining = await txn.query(
        'playlist_tracks',
        columns: ['track_id'],
        where: 'playlist_id = ?',
        whereArgs: [playlistId],
        orderBy: 'position',
      );
      for (var index = 0; index < remaining.length; index++) {
        await txn.update(
          'playlist_tracks',
          {'position': index},
          where: 'playlist_id = ? AND track_id = ?',
          whereArgs: [playlistId, remaining[index]['track_id']],
        );
      }
    });
  }

  Future<void> dispose() => _db.close();
}

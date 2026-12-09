import 'dart:io';
import 'dart:isolate';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'track.dart';

class LibraryStore {
  LibraryStore._(this._db);
  final Database _db;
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
      version: 2,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await db.execute('''CREATE TABLE tracks(
          id TEXT PRIMARY KEY, path TEXT NOT NULL UNIQUE, title TEXT NOT NULL,
          artist TEXT NOT NULL, album TEXT NOT NULL, duration_ms INTEGER NOT NULL,
          track_number INTEGER, favorite INTEGER NOT NULL DEFAULT 0,
          play_count INTEGER NOT NULL DEFAULT 0, artwork_path TEXT)''');
        await db.execute(
          '''CREATE TABLE playlists(
          id TEXT PRIMARY KEY, name TEXT NOT NULL, created_at INTEGER NOT NULL)''',
        );
        await db.execute('''CREATE TABLE playlist_tracks(
          playlist_id TEXT NOT NULL, track_id TEXT NOT NULL, position INTEGER NOT NULL,
          PRIMARY KEY(playlist_id, track_id),
          FOREIGN KEY(playlist_id) REFERENCES playlists(id) ON DELETE CASCADE,
          FOREIGN KEY(track_id) REFERENCES tracks(id) ON DELETE CASCADE)''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE tracks ADD COLUMN artwork_path TEXT');
        }
      },
    );
    return LibraryStore._(db);
  }

  Future<List<Track>> tracks() async {
    final rows = await _db.query(
      'tracks',
      columns: ['*', 'rowid AS import_order'],
      orderBy: 'title COLLATE NOCASE',
    );
    return rows.map(Track.fromMap).toList();
  }

  Future<List<Track>> favorites() async {
    final rows = await _db.query(
      'tracks',
      where: 'favorite = 1',
      orderBy: 'title COLLATE NOCASE',
    );
    return rows.map(Track.fromMap).toList();
  }

  Future<int> importPaths(Iterable<String> paths) async {
    final seen = <String>{};
    var imported = 0;
    final appSupport = await getApplicationSupportDirectory();
    final artworkDir = Directory(p.join(appSupport.path, 'artwork'));
    await artworkDir.create(recursive: true);
    for (final path in paths) {
      final normalized = p.normalize(path);
      if (!seen.add(normalized) ||
          !_extensions.contains(p.extension(path).toLowerCase())) {
        continue;
      }
      try {
        final file = File(path);
        if (!await file.exists()) continue;
        final data = await Isolate.run(
          () => _readMetadata(path, artworkDir.path),
        );
        await _db.insert(
          'tracks',
          data,
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        if (await _db
            .rawQuery('SELECT changes() AS changed')
            .then((rows) => rows.first['changed'] == 1)) {
          imported++;
        }
      } on Object {
        // Invalid or unsupported files are skipped without stopping the scan.
      }
    }
    return imported;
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
      'title': _clean(meta.title) ?? base,
      'artist': _clean(meta.artist) ?? 'Unknown artist',
      'album': _clean(meta.album) ?? 'Unknown album',
      'duration_ms': meta.duration?.inMilliseconds ?? 0,
      'track_number': meta.trackNumber,
      'favorite': 0,
      'play_count': 0,
      'artwork_path': artworkPath,
    };
  }

  static String? _clean(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  Future<void> setFavorite(Track track, bool favorite) => _db.update(
    'tracks',
    {'favorite': favorite ? 1 : 0},
    where: 'id = ?',
    whereArgs: [track.id],
  );

  Future<void> recordPlay(Track track) => _db.rawUpdate(
    'UPDATE tracks SET play_count = play_count + 1 WHERE id = ?',
    [track.id],
  );

  Future<List<Map<String, Object?>>> playlists() =>
      _db.query('playlists', orderBy: 'name COLLATE NOCASE');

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

  Future<Map<String, List<Track>>> playlistPreviews() async {
    final rows = await _db.rawQuery('''SELECT playlist_tracks.playlist_id,
      tracks.* FROM playlist_tracks JOIN tracks ON tracks.id = playlist_tracks.track_id
      ORDER BY playlist_tracks.playlist_id, playlist_tracks.position''');
    final result = <String, List<Track>>{};
    for (final row in rows) {
      (result[row['playlist_id']! as String] ??= []).add(Track.fromMap(row));
    }
    return result;
  }

  Future<List<Track>> playlistTracks(String playlistId) async {
    final rows = await _db.rawQuery(
      '''SELECT tracks.* FROM tracks
      JOIN playlist_tracks ON tracks.id = playlist_tracks.track_id
      WHERE playlist_tracks.playlist_id = ? ORDER BY playlist_tracks.position''',
      [playlistId],
    );
    return rows.map(Track.fromMap).toList();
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

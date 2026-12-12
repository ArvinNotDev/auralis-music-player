import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'library_store.dart';

enum AudioAccess { unknown, unsupported, available, needed, denied, blocked }

class DeviceDiscovery extends ChangeNotifier {
  DeviceDiscovery(
    this.store,
    this.prefs,
    this.refresh, {
    required this.canScan,
  });
  final LibraryStore store;
  final SharedPreferences prefs;
  final Future<void> Function() refresh;
  final bool Function() canScan;
  Future<void> get idle async {
    await _active;
  }

  bool requesting = false;
  AudioAccess access = AudioAccess.unknown;
  bool scanning = false;
  bool failed = false;
  int examined = 0;
  int added = 0;
  int indexed = 0;
  bool _running = false;
  bool _disposed = false;
  Future<void>? _active;
  DateTime? _last;
  bool get completed => prefs.getBool('device_discovery_complete') ?? false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> prepare() async {
    if (!Platform.isAndroid) return;
    try {
      store.mediaAccess =
          await mediaChannel.invokeMethod<String>('access') == 'granted';
    } on PlatformException {
      /* Manual imports remain available. */
    } on MissingPluginException {
      /* Host bridge is optional. */
    }
  }

  void resume() {
    if (_disposed || _running) return;
    // Permission is always rechecked on resume, including returns from Settings.
    unawaited(sync());
  }

  Future<void> openSettings() async {
    try {
      await mediaChannel.invokeMethod<void>('settings');
    } on PlatformException {
      failed = true;
      _notify();
    } on MissingPluginException {
      access = AudioAccess.unsupported;
      _notify();
    }
  }

  Future<void> sync({bool request = false, bool force = false}) {
    if (_disposed) return Future.value();
    if (_running) return _active ?? Future.value();
    _running = true;
    requesting = request;
    if (request) _notify();
    final task = _sync(request: request, force: force).whenComplete(() {
      _running = false;
      requesting = false;
      _active = null;
      _notify();
    });
    _active = task;
    return task;
  }

  Future<void> _sync({required bool request, required bool force}) async {
    try {
      if (!Platform.isAndroid) {
        access = AudioAccess.unsupported;
        _notify();
        return;
      }
      final previous = access;
      final status = await mediaChannel.invokeMethod<String>(
        request ? 'request' : 'access',
      );
      access = switch (status) {
        'granted' => AudioAccess.available,
        'blocked' => AudioAccess.blocked,
        'denied' => AudioAccess.denied,
        _ => AudioAccess.needed,
      };
      final hasAccess = access == AudioAccess.available;
      final accessChanged = store.mediaAccess != hasAccess;
      store.mediaAccess = hasAccess;
      if (accessChanged) await refresh();
      if (previous != access || accessChanged) _notify();
      if (!hasAccess || _disposed || !canScan()) return;
      final now = DateTime.now();
      if (!force &&
          !request &&
          !accessChanged &&
          _last != null &&
          now.difference(_last!) < const Duration(seconds: 12)) {
        return;
      }
      _last = now;
      final before = await _volumes();
      final detached = await store.hideDetachedVolumes(before.keys);
      var delta = detached > 0;
      final artworkPending = await store.pendingArtworkCount() > 0;
      final todo = <String, Map<String, Object?>>{};
      for (final entry in before.entries) {
        final old = await store.scanState(entry.key);
        final info = entry.value;
        final generation = info['generation'] as int?;
        final oldGeneration = old?['generation'] as int?;
        final sameVersion = info['version'] == old?['version'];
        final attached = old?['attached'] == 1;
        // Generation is not available on API <30; check its lightweight index
        // at most every few minutes unless the user asks for a refresh.
        final checked = old?['checked'] as int? ?? 0;
        if (!force &&
            !failed &&
            !artworkPending &&
            attached &&
            sameVersion &&
            (generation != null
                ? generation == oldGeneration
                : now.millisecondsSinceEpoch - checked < 180000)) {
          continue;
        }
        todo[entry.key] = {
          ...info,
          'since':
              !force &&
                  !artworkPending &&
                  attached &&
                  sameVersion &&
                  generation != null &&
                  oldGeneration != null &&
                  oldGeneration <= generation
              ? oldGeneration
              : null,
        };
      }
      if (delta) await refresh();
      if (todo.isEmpty) {
        indexed = await store.indexedMediaCount();
        if (!completed) await prefs.setBool('device_discovery_complete', true);
        failed = false;
        _notify();
        return;
      }
      failed = false;
      scanning = true;
      examined = 0;
      added = 0;
      indexed = await store.indexedMediaCount();
      _notify();
      final artworkDir = await store.deviceArtworkDirectory();
      final token = now.microsecondsSinceEpoch;
      var unstable = false;
      for (final entry in todo.entries) {
        if (_disposed) return;
        final volume = entry.key;
        final info = entry.value;
        final since = info['since'];
        var cursor = -1;
        var lastPublish = DateTime.now();
        while (!_disposed) {
          final rows = await _page(
            volume,
            cursor,
            since: since,
            through: info['generation'],
          );
          if (rows.isEmpty) break;
          cursor = rows.last['key']! as int;
          final result = await store.indexMediaPage(
            volume,
            info['version']! as String,
            rows,
            artworkDir,
          );
          added += result.added;
          examined += rows.length;
          delta = delta || result.changed;
          if (DateTime.now().difference(lastPublish) >
              const Duration(milliseconds: 1000)) {
            if (delta) await refresh();
            delta = false;
            indexed = await store.indexedMediaCount();
            lastPublish = DateTime.now();
            _notify();
          }
        }
        cursor = -1;
        while (!_disposed) {
          final rows = await _page(volume, cursor, identities: true);
          if (rows.isEmpty) break;
          cursor = rows.last['key']! as int;
          await store.markMediaSeen(
            volume,
            rows.map((row) => row['uri']).whereType<String>(),
            token,
          );
        }
        if (_disposed) return;
        final after = (await _volumes())[volume];
        // Never retire tracks from a snapshot that changed while we read it.
        if (after == null ||
            after['version'] != info['version'] ||
            after['generation'] != info['generation']) {
          unstable = true;
          continue;
        }
        await store.finishMediaVolume(
          volume,
          token,
          info,
          now.millisecondsSinceEpoch,
        );
        delta = true;
      }
      if (delta) await refresh();
      indexed = await store.indexedMediaCount();
      if (!unstable) {
        await prefs.setBool('device_discovery_complete', true);
      } else {
        // Leave uncommitted checkpoints for the next resume or explicit retry.
        failed = true;
      }
    } on MissingPluginException {
      access = AudioAccess.unsupported;
    } on Object {
      if (!_disposed) {
        failed = true;
        // Already committed batches must remain visible, even on partial failure.
        try {
          await refresh();
        } on Object {
          /* keep prior UI */
        }
      }
    } finally {
      scanning = false;
    }
  }

  Future<Map<String, Map<String, Object?>>> _volumes() async {
    final values =
        await mediaChannel.invokeListMethod<Object?>('volumes') ?? [];
    return {
      for (final value in values.cast<Map>())
        value['name'] as String: Map<String, Object?>.from(value),
    };
  }

  Future<List<Map<String, Object?>>> _page(
    String volume,
    int after, {
    Object? since,
    Object? through,
    bool identities = false,
  }) async {
    final values =
        await mediaChannel.invokeListMethod<Object?>('page', {
          'volume': volume,
          'after': after,
          'since': since,
          'through': through,
          'identities': identities,
        }) ??
        [];
    return [
      for (final value in values.cast<Map>()) Map<String, Object?>.from(value),
    ];
  }

  Future<void> close() async {
    _disposed = true;
    await _active;
    dispose();
  }
}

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
  }) {
    mediaChannel.setMethodCallHandler(_handleNativeCall);
  }
  final LibraryStore store;
  final SharedPreferences prefs;
  final Future<void> Function() refresh;
  final bool Function() canScan;
  Future<void> get idle async {
    await _active;
    await _mediaProcessing;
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
  bool _processingMediaChanges = false;
  Future<void>? _active;
  Future<void>? _mediaProcessing;
  DateTime? _last;
  Timer? _mediaChangeTimer;
  final Set<String> _pendingMediaUris = <String>{};
  bool _pendingBroadMediaChange = false;
  bool get completed => prefs.getBool('device_discovery_complete') ?? false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method != 'mediaChanged') {
      throw MissingPluginException('Unsupported discovery callback.');
    }
    final uri = call.arguments as String?;
    if (uri == null || uri.isEmpty) {
      _pendingBroadMediaChange = true;
    } else {
      _pendingMediaUris.add(uri);
    }
    _scheduleMediaChangeProcessing();
    return null;
  }

  void _scheduleMediaChangeProcessing([
    Duration delay = const Duration(milliseconds: 250),
  ]) {
    if (_disposed || _mediaChangeTimer?.isActive == true) return;
    _mediaChangeTimer = Timer(delay, () {
      _mediaChangeTimer = null;
      _mediaProcessing = _processMediaChanges().whenComplete(() {
        _mediaProcessing = null;
      });
    });
  }

  Future<void> _processMediaChanges() async {
    if (_disposed) return;
    if (!canScan() || _running || _processingMediaChanges) {
      _scheduleMediaChangeProcessing(const Duration(milliseconds: 800));
      return;
    }
    _processingMediaChanges = true;

    final uris = _pendingMediaUris.toList(growable: false);
    _pendingMediaUris.clear();
    final broadChange = _pendingBroadMediaChange;
    _pendingBroadMediaChange = false;
    final grouped = <String, Map<int, String>>{};
    var handledAll = true;
    var changed = false;
    var newTracks = 0;

    for (final rawUri in uris) {
      final uri = Uri.tryParse(rawUri);
      if (uri == null ||
          uri.scheme != 'content' ||
          uri.authority != 'media' ||
          uri.pathSegments.length != 4 ||
          uri.pathSegments[1] != 'audio' ||
          uri.pathSegments[2] != 'media') {
        handledAll = false;
        continue;
      }
      final id = int.tryParse(uri.pathSegments.last);
      if (id == null) {
        handledAll = false;
        continue;
      }
      grouped.putIfAbsent(uri.pathSegments.first, () => <int, String>{})[id] =
          rawUri;
    }

    try {
      if (grouped.isNotEmpty) {
        final volumes = await _volumes();
        final artworkDir = await store.deviceArtworkDirectory();

        for (final entry in grouped.entries) {
          if (_disposed) return;
          final volume = entry.key;
          final info = volumes[volume];
          final items = entry.value;
          if (info == null) {
            for (final uri in items.values) {
              changed = await store.markMediaMissing(uri) || changed;
            }
            continue;
          }

          final ids = items.keys.toList(growable: false);
          for (var offset = 0; offset < ids.length; offset += 100) {
            if (_disposed) return;
            final batchIds = ids.skip(offset).take(100).toList(growable: false);
            final values = await mediaChannel.invokeListMethod<Object?>(
              'items',
              {'volume': volume, 'ids': batchIds},
            );
            final rows = [
              for (final value in values ?? const <Object?>[])
                Map<String, Object?>.from(value as Map),
            ];
            final byId = <int, Map<String, Object?>>{
              for (final row in rows)
                if (row['key'] is int) row['key']! as int: row,
            };
            final indexable = <Map<String, Object?>>[];
            for (final id in batchIds) {
              final originalUri = items[id];
              if (originalUri == null) continue;
              final row = byId[id];
              if (row == null || row['uri'] == null) {
                changed = await store.markMediaMissing(originalUri) || changed;
              } else {
                indexable.add(row);
              }
            }
            if (indexable.isEmpty) continue;
            final result = await store.indexMediaPage(
              volume,
              info['version']! as String,
              indexable,
              artworkDir,
            );
            changed = changed || result.changed;
            newTracks += result.added;
            examined += indexable.length;
          }
        }
      }

      if (changed) await refresh();
      if (newTracks > 0) added += newTracks;
      if (changed || newTracks > 0) {
        indexed = await store.indexedMediaCount();
        _notify();
      }
      if (broadChange || !handledAll) {
        _processingMediaChanges = false;
        await sync(force: true, immediate: true);
      }
    } on Object {
      _processingMediaChanges = false;
      if (!_disposed) await sync(force: true, immediate: true);
    } finally {
      _processingMediaChanges = false;
      if (_pendingBroadMediaChange || _pendingMediaUris.isNotEmpty) {
        _mediaChangeTimer?.cancel();
        _mediaChangeTimer = null;
        _scheduleMediaChangeProcessing(
          const Duration(milliseconds: 180),
        );
      }
    }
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
    // Recheck the whole MediaStore index after a cold start on older Android
    // versions, which do not expose generation-based incremental scans.
    unawaited(sync(immediate: _last == null));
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

  Future<void> sync({
    bool request = false,
    bool force = false,
    bool immediate = false,
  }) {
    if (_disposed) return Future.value();
    if (_running) return _active ?? Future.value();
    if (_processingMediaChanges) {
      final processing = _mediaProcessing;
      return processing?.then(
            (_) => sync(request: request, force: force, immediate: immediate),
          ) ??
          Future<void>.value();
    }
    _running = true;
    requesting = request;
    if (request) _notify();
    final task = _sync(
      request: request,
      force: force,
      immediate: immediate,
    ).whenComplete(() {
      _running = false;
      requesting = false;
      _active = null;
      _notify();
      if (_pendingBroadMediaChange || _pendingMediaUris.isNotEmpty) {
        _scheduleMediaChangeProcessing();
      }
    });
    _active = task;
    return task;
  }

  Future<void> _sync({
    required bool request,
    required bool force,
    required bool immediate,
  }) async {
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
          !immediate &&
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
        final checkedAt = DateTime.fromMillisecondsSinceEpoch(checked);
        final reconciliationDue = old != null &&
            now.difference(checkedAt) >= const Duration(minutes: 30);
        if (!force &&
            !failed &&
            !artworkPending &&
            !reconciliationDue &&
            attached &&
            sameVersion &&
            (generation != null
                ? generation == oldGeneration
                : !immediate &&
                    now.millisecondsSinceEpoch - checked < 180000)) {
          continue;
        }
        final needsReconciliation = force ||
            failed ||
            old == null ||
            !attached ||
            !sameVersion ||
            (generation != null &&
                (oldGeneration == null || oldGeneration > generation)) ||
            reconciliationDue ||
            (generation == null &&
                now.millisecondsSinceEpoch - checked >= 180000);
        todo[entry.key] = {
          ...info,
          'reconcile': needsReconciliation,
          'since':
              !force &&
                  !failed &&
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
        if (info['reconcile'] == true) {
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
        if (info['reconcile'] == true) {
          await store.finishMediaVolume(
            volume,
            token,
            info,
            now.millisecondsSinceEpoch,
          );
          delta = true;
        } else {
          await store.saveMediaVolumeCheckpoint(volume, info);
        }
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
    _mediaChangeTimer?.cancel();
    _mediaChangeTimer = null;
    mediaChannel.setMethodCallHandler(null);
    await _active;
    await _mediaProcessing;
    dispose();
  }
}

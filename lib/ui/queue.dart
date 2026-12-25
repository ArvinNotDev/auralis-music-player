import 'package:audio_service/audio_service.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/app_controller.dart';
import 'components.dart';
import 'player.dart';
import 'tracks.dart';

Future<void> openQueue(BuildContext context, AppController app) => sheet<void>(
  context,
  context.t('Queue'),
  (context, scrollController) => _Queue(
    app: app,
    scrollController: scrollController,
  ),
  fraction: .84,
);

class _Queue extends StatefulWidget {
  const _Queue({required this.app, required this.scrollController});
  final AppController app;
  final ScrollController scrollController;
  @override
  State<_Queue> createState() => _QueueState();
}

class _QueueState extends State<_Queue> {
  bool _mutating = false;
  AppController get app => widget.app;

  Future<void> _change(Future<void> Function() operation) async {
    if (_mutating) return;
    setState(() => _mutating = true);
    await attempt(context, operation, error: playbackError);
    if (mounted) setState(() => _mutating = false);
  }

  Future<void> _clear() async {
    final shouldClear = await confirm(
      context,
      context.t('Clear the queue?'),
      context.t(
        'Playback will stop and all tracks will be removed from the queue.',
      ),
      context.t('Clear'),
    );
    if (mounted && shouldClear) await _change(app.playback.clearQueue);
  }

  Future<void> _menu(List<MediaItem> items, int index) async {
    final choice = await options(context, items[index].title, [
      (
        value: false,
        label: context.t('Play'),
        icon: Icons.play_arrow_rounded,
        selected: false,
      ),
      (
        value: true,
        label: context.t('Remove from queue'),
        icon: Icons.remove_circle_outline_rounded,
        selected: false,
      ),
    ]);
    if (!mounted ||
        choice == null ||
        !identical(items, app.playback.queue.value)) {
      return;
    }
    if (choice) {
      await _change(() => app.playback.removeQueueItemAt(index));
    } else {
      await attempt(
        context,
        () => app.playback.skipToQueueItem(index),
        error: playbackError,
      );
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<MediaItem>>(
    stream: app.playback.queue,
    initialData: app.playback.queue.value,
    builder: (context, queue) {
      final items = queue.data ?? const <MediaItem>[];
      if (items.isEmpty) {
        return ListView(
          controller: widget.scrollController,
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          children: [
            BlankState(
              icon: Icons.queue_music_rounded,
              title: context.t('Queue is empty'),
              detail: context.t('Use a song’s menu to add it to the queue.'),
            ),
          ],
        );
      }
      final seen = <String, int>{};
      final keys = [
        for (final item in items)
          (
            item.id,
            seen.update(item.id, (count) => count + 1, ifAbsent: () => 0),
          ),
      ];
      return StreamBuilder<(int?, AudioServiceShuffleMode)>(
        stream: app.playback.playbackState
            .map((state) => (state.queueIndex, state.shuffleMode))
            .distinct(),
        initialData: (
          app.playback.currentTrackIndex,
          app.playback.playbackState.value.shuffleMode,
        ),
        builder: (context, state) {
          final current = state.data?.$1 ?? -1;
          final shuffled = state.data?.$2 != AudioServiceShuffleMode.none;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 12, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tracksCount(context, items.length),
                        style: context.muted,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ModeButton(app: app, shuffle: true),
                    ModeButton(app: app, shuffle: false),
                    LiquidIcon(
                      tooltip: context.t('Clear queue'),
                      onPressed: _mutating ? null : _clear,
                      icon: const Icon(Icons.delete_sweep_outlined),
                    ),
                  ],
                ),
              ),
              if (shuffled)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    context.t(
                      'Queue is shown in source order while shuffle is on.',
                    ),
                    style: context.muted,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              SizedBox(
                height: 2,
                child: _mutating
                    ? const LinearProgressIndicator(minHeight: 2)
                    : null,
              ),
              const SizedBox(height: 4),
              Expanded(
                child: ReorderableListView.builder(
                  scrollController: widget.scrollController,
                  buildDefaultDragHandles: false,
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                  itemCount: items.length,
                  onReorderItem: (oldIndex, newIndex) {
                    if (identical(items, app.playback.queue.value)) {
                      _change(
                        () => app.playback.reorderQueue(oldIndex, newIndex),
                      );
                    }
                  },
                  proxyDecorator: (child, _, animation) => AnimatedBuilder(
                    animation: animation,
                    child: child,
                    builder: (context, child) => Transform.scale(
                      scale: MediaQuery.disableAnimationsOf(context)
                          ? 1.0
                          : 1 + animation.value * .025,
                      child: Material(
                        elevation: 0,
                        color: context.colors.surface,
                        borderRadius: BorderRadius.circular(14),
                        child: child,
                      ),
                    ),
                  ),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final active = index == current;
                    final section = active
                        ? 'Now playing'
                        : shuffled
                        ? null
                        : current >= 0 && index == 0
                        ? 'Previously played'
                        : index == current + 1
                        ? 'Up next'
                        : null;
                    return Column(
                      key: ValueKey(keys[index]),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (section != null)
                          Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              10,
                              8,
                              0,
                              3,
                            ),
                            child: Text(
                              context.t(section),
                              style: context.type.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: active
                                    ? context.colors.primary
                                    : context.colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        withoutTapFeedback(
                          context,
                          ListTile(
                            onLongPress: _mutating
                                ? null
                                : () => _menu(items, index),
                            selected: active,
                            selectedTileColor: context.colors.primary
                                .withValues(alpha: .10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                            contentPadding: const EdgeInsetsDirectional.only(
                              start: 7,
                              end: 0,
                            ),
                            minLeadingWidth: 0,
                            horizontalTitleGap: 8,
                            leading: SizedBox.square(
                              dimension: 40,
                              child: Artwork(
                                path: artworkPath(item.artUri),
                                decodeSize: 135,
                              ),
                            ),
                            title: Text(
                              item.title,
                              style: context.type.titleMedium?.copyWith(
                                fontWeight: active
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: active
                                    ? context.colors.primary
                                    : context.colors.onSurface,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              context.artist(item.artist),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: _mutating
                                ? null
                                : () => attempt(
                                    context,
                                    () => app.playback.skipToQueueItem(index),
                                    error: playbackError,
                                  ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (item.duration != null &&
                                    MediaQuery.sizeOf(context).width > 380 &&
                                    MediaQuery.textScalerOf(context).scale(12) <
                                        17)
                                  Text(
                                    context.time(item.duration!),
                                    textDirection: TextDirection.ltr,
                                    style: context.type.bodySmall,
                                  ),
                                LiquidIcon(
                                  tooltip: context.t('More options'),
                                  onPressed: _mutating
                                      ? null
                                      : () => _menu(items, index),
                                  icon: const Icon(
                                    Icons.more_horiz_rounded,
                                    size: 20,
                                  ),
                                ),
                                ReorderableDragStartListener(
                                  index: index,
                                  enabled: !_mutating,
                                  child: Tooltip(
                                    message: context.t('Reorder'),
                                    child: SizedBox(
                                      width: 48,
                                      height: 48,
                                      child: Icon(
                                        Icons.drag_handle_rounded,
                                        size: 21,
                                        color: context.colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

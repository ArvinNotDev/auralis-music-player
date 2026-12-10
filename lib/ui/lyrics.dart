// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:audio_service/audio_service.dart';

import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/lyrics.dart';
import 'components.dart';

Future<void> openLyrics(
  BuildContext context,
  AppController app,
  MediaItem item,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  barrierColor: Colors.black.withValues(alpha: .42),
  builder: (context) => DraggableScrollableSheet(
    initialChildSize: .90,
    minChildSize: .42,
    maxChildSize: .96,
    snap: true,
    snapSizes: const [.62, .90],
    shouldCloseOnMinExtent: true,
    builder: (context, controller) => Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        8,
        10,
        8 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Glass(
        radius: 29,
        child: _LyricsPanel(app: app, item: item, scrollController: controller),
      ),
    ),
  ),
);

class _LyricsPanel extends StatefulWidget {
  const _LyricsPanel({
    required this.app,
    required this.item,
    required this.scrollController,
  });
  final AppController app;
  final MediaItem item;
  final ScrollController scrollController;

  @override
  State<_LyricsPanel> createState() => _LyricsPanelState();
}

class _LyricsPanelState extends State<_LyricsPanel> {
  LyricsRecord? _record;
  bool _loading = false;
  String? _error;
  int _lastActive = -1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    if (_loading && !force) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      var record = await widget.app.library.lyrics(widget.item.id);
      final retryNotFound =
          record?.source == 'not_found' &&
          DateTime.now().millisecondsSinceEpoch - record!.updatedAt >
              const Duration(days: 7).inMilliseconds;
      final needsLookup = force || record == null || retryNotFound;
      if (needsLookup) {
        try {
          final fetched = await LyricsLookup.find(
            trackId: widget.item.id,
            title: widget.item.title,
            artist: widget.item.artist ?? '',
            album: widget.item.album ?? '',
            duration: widget.item.duration ?? Duration.zero,
          );
          if (fetched != null) {
            await widget.app.library.saveLyrics(fetched);
            record = fetched;
          } else {
            record = LyricsRecord(
              trackId: widget.item.id,
              plain: '',
              synced: '',
              source: 'not_found',
              updatedAt: DateTime.now().millisecondsSinceEpoch,
            );
            await widget.app.library.saveLyrics(record);
          }
        } catch (_) {
          if (record == null || record.source == 'not_found') {
            _error = 'Lyrics could not be loaded. Check your connection.';
          }
        }
      }
      if (mounted) setState(() => _record = record);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit() async {
    final plain = TextEditingController(text: _record?.plain ?? '');
    final synced = TextEditingController(text: _record?.synced ?? '');
    final value = await showDialog<({String plain, String synced})>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('Edit lyrics')),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: plain,
                  minLines: 4,
                  maxLines: 8,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(
                    labelText: context.t('Plain lyrics'),
                    hintText: context.t('Paste or write the lyrics here'),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: synced,
                  minLines: 4,
                  maxLines: 8,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(
                    labelText: context.t('Synced LRC'),
                    hintText: '[00:12.40] Lyrics line',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, (
              plain: plain.text,
              synced: synced.text,
            )),
            child: Text(context.t('Save')),
          ),
        ],
      ),
    );
    plain.dispose();
    synced.dispose();
    if (!mounted || value == null) return;
    final plainText = value.plain.trim();
    final syncedText = value.synced.trim();
    if (plainText.isEmpty && syncedText.isEmpty) {
      await widget.app.library.deleteLyrics(widget.item.id);
      setState(() => _record = null);
      return;
    }
    final saved = LyricsRecord(
      trackId: widget.item.id,
      plain: plainText,
      synced: syncedText,
      source: 'manual',
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await widget.app.library.saveLyrics(saved);
    if (mounted) setState(() => _record = saved);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(10, 2, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.t('Lyrics'), style: context.type.titleLarge),
                    Text(
                      '${widget.item.title} · ${context.artist(widget.item.artist)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.muted,
                    ),
                  ],
                ),
              ),
              LiquidIcon(
                tooltip: context.t('Find lyrics online'),
                onPressed: _loading ? null : () => _load(force: true),
                icon: const Icon(Icons.travel_explore_rounded),
              ),
              LiquidIcon(
                tooltip: context.t('Edit lyrics'),
                onPressed: _edit,
                icon: const Icon(Icons.edit_rounded),
              ),
            ],
          ),
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: StreamBuilder<Duration>(
            stream: widget.app.playback.player.positionStream,
            initialData: widget.app.playback.player.position,
            builder: (context, snapshot) =>
                _lyricsContent(context, snapshot.data ?? Duration.zero),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            context.t(switch (_record?.source) {
              'LRCLIB' => 'Lyrics from LRCLIB',
              'manual' => 'Saved on this device',
              'not_found' => 'No lyrics found online yet',
              _ => 'Lyrics are looked up by song title and artist',
            }),
            textAlign: TextAlign.center,
            style: context.type.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _lyricsContent(BuildContext context, Duration position) {
    final record = _record;
    final source = record?.synced.trim().isNotEmpty == true
        ? record!.synced
        : record?.plain ?? '';
    final lines = parseLrc(source);
    if (lines.isNotEmpty) {
      var low = 0;
      var high = lines.length;
      while (low < high) {
        final middle = (low + high) >> 1;
        if (lines[middle].at <= position) {
          low = middle + 1;
        } else {
          high = middle;
        }
      }
      final active = (low - 1).clamp(0, lines.length - 1);
      if (active != _lastActive) {
        _lastActive = active;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final scroll = widget.scrollController;
          if (!scroll.hasClients || !mounted) return;
          final target = (active * 68.0).clamp(
            0.0,
            scroll.position.maxScrollExtent,
          );
          scroll.animateTo(
            target,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
        });
      }
      return ListView.builder(
        controller: widget.scrollController,
        itemExtent: 68,
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
        itemCount: lines.length,
        itemBuilder: (context, index) => Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'sans-serif-rounded',
              fontSize: index == active ? 23 : 17,
              height: 1.2,
              fontWeight: index == active ? FontWeight.w700 : FontWeight.w500,
              color: context.colors.onSurface.withValues(
                alpha: index == active ? 1 : .52,
              ),
            ),
            child: Text(
              lines[index].text.isEmpty ? '♪' : lines[index].text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      );
    }

    final plain = record?.plain.trim() ?? '';
    if (plain.isNotEmpty) {
      return SingleChildScrollView(
        controller: widget.scrollController,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
        child: Text(
          plain,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'sans-serif-rounded',
            fontSize: 20,
            height: 1.8,
            color: context.colors.onSurface,
          ),
        ),
      );
    }
    return Center(
      child: BlankState(
        icon: Icons.lyrics_rounded,
        title: context.t(_error == null ? 'Lyrics not found' : _error!),
        detail: context.t(
          'Add lyrics yourself, or search again when you are online.',
        ),
        action: TextButton.icon(
          onPressed: _edit,
          icon: const Icon(Icons.edit_rounded),
          label: Text(context.t('Add lyrics')),
        ),
      ),
    );
  }
}

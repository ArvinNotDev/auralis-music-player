import 'dart:async';
import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;

import '../app/glass_appearance.dart';
import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/lyrics.dart';
import '../music/picked_file.dart';
import 'components.dart';

Future<void> openLyrics(
  BuildContext context,
  AppController app,
  MediaItem item,
) async {
  if (AuralisGlassAppearance.isLiquid(context)) {
    final controller = ScrollController();
    try {
      await liquid.GlassModalSheet.show<void>(
        context: context,
        halfSize: .90,
        fullSize: .96,
        initialState: liquid.GlassSheetState.half,
        detents: const {
          liquid.GlassSheetDetent.medium,
          liquid.GlassSheetDetent.large,
        },
        surfaceStyle: liquid.GlassSurfaceStyle.glass,
        builder: (context) => SafeArea(
          top: false,
          child: liquid.InheritedGlassSurfaceStyle(
            surfaceStyle: liquid.GlassSurfaceStyle.solid,
            child: _LyricsPanel(
              app: app,
              item: item,
              scrollController: controller,
            ),
          ),
        ),
      );
    } finally {
      controller.dispose();
    }
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .42),
    isDismissible: true,
    enableDrag: true,
    builder: (context) => Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).pop(),
            child: const SizedBox.expand(),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: DraggableScrollableSheet(
            initialChildSize: .90,
            minChildSize: .42,
            maxChildSize: .96,
            snap: true,
            snapSizes: const [.62, .90],
            builder: (context, controller) => SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  Positioned.fill(
                    child: Glass(
                      radius: 34,
                      blur: true,
                      elevation: true,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  _LyricsPanel(
                    app: app,
                    item: item,
                    scrollController: controller,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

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
  List<TimedLyricLine> _lines = const [];
  bool _loading = true;
  bool _editing = false;
  bool _follow = true;
  String? _error;
  int _lastActive = -2;

  bool get _busy => _loading || _editing;
  bool get _current =>
      widget.app.playback.mediaItem.value?.id == widget.item.id;

  @override
  void initState() {
    super.initState();
    unawaited(_load(initial: true));
  }

  void _setRecord(LyricsRecord? record) {
    _record = record;
    _lines = parseLrc(record?.synced ?? '');
    _lastActive = -2;
  }

  Future<void> _load({bool initial = false}) async {
    if (!initial) {
      if (_busy) return;
      setState(() => _loading = true);
    }
    try {
      final library = widget.app.library;
      final id = widget.item.id;
      final saved = await library.lyrics(id);
      if (!mounted) return;
      setState(() {
        _error = null;
        if (!identical(_record, saved)) _setRecord(saved);
      });
      if (initial && saved != null) {
        final staleMiss =
            saved.source == 'not_found' &&
            DateTime.now().millisecondsSinceEpoch - saved.updatedAt >
                const Duration(days: 7).inMilliseconds;
        if (!staleMiss) return;
      }
      final fetched = await LyricsLookup.find(
        trackId: id,
        title: widget.item.title,
        artist: widget.item.artist ?? '',
        album: widget.item.album ?? '',
        duration: widget.item.duration ?? Duration.zero,
      );
      if (!mounted) return;
      if (fetched == null && saved != null && !saved.isEmpty) {
        feedback(context, context.t('Lyrics not found'));
        return;
      }
      if (fetched != null && saved?.source == 'manual') {
        final replace = await confirm(
          context,
          context.t('Replace saved lyrics?'),
          context.t(
            'The online result will replace your saved lyrics for this track.',
          ),
          context.t('Replace'),
        );
        if (!mounted || !replace) return;
      }
      final updated =
          fetched ??
          LyricsRecord(
            trackId: id,
            plain: '',
            synced: '',
            source: 'not_found',
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          );
      await library.saveLyrics(updated);
      if (mounted) setState(() => _setRecord(updated));
    } on Exception {
      if (mounted) {
        const error = 'Lyrics could not be loaded. Check your connection.';
        setState(() => _error = error);
        if (_record?.isEmpty == false) feedback(context, context.t(error));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit({bool importFile = false}) async {
    if (_busy) return;
    setState(() => _editing = true);
    try {
      var plain = _record?.plain ?? '';
      var synced = _record?.synced ?? '';
      if (importFile) {
        final result = await FilePicker.pickFiles(
          dialogTitle: context.t('Import LRC file'),
          type: FileType.any,
          withData: false,
          withReadStream: true,
        );
        if (!mounted || result == null) return;
        final file = result.files.single;
        if (!file.name.toLowerCase().endsWith('.lrc'))
          throw const FormatException();
        synced = utf8.decode(await readPickedFile(file, maxBytes: 512 * 1024));
        if (!mounted) return;
      }
      final bool? save;
      if (AuralisGlassAppearance.isLiquid(context)) {
        final result = await _editLiquidLyrics(plain, synced);
        save = result.$1;
        plain = result.$2;
        synced = result.$3;
      } else {
        final form = GlobalKey<FormState>();
        save = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(context.t('Edit lyrics')),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        initialValue: plain,
                        onChanged: (value) => plain = value,
                        minLines: 3,
                        maxLines: 7,
                        keyboardType: TextInputType.multiline,
                        decoration: InputDecoration(
                          labelText: context.t('Plain lyrics'),
                          hintText: context.t('Paste or write the lyrics here'),
                          alignLabelWithHint: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: synced,
                        onChanged: (value) => synced = value,
                        minLines: 3,
                        maxLines: 7,
                        keyboardType: TextInputType.multiline,
                        validator: (value) =>
                            value != null &&
                                value.trim().isNotEmpty &&
                                parseLrc(value).isEmpty
                            ? context.t(
                                'Add at least one valid LRC timestamp.',
                              )
                            : null,
                        decoration: InputDecoration(
                          labelText: context.t('Synced LRC'),
                          hintText: '[00:12.40] ♪',
                          alignLabelWithHint: true,
                          errorMaxLines: 2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.t('Cancel')),
              ),
              FilledButton(
                onPressed: () {
                  if (form.currentState?.validate() == true)
                    Navigator.pop(context, true);
                },
                child: Text(context.t('Save')),
              ),
            ],
          ),
        );
      }
      if (!mounted || save != true) return;
      final library = widget.app.library;
      final lyrics = LyricsRecord(
        trackId: widget.item.id,
        plain: plain.trim(),
        synced: synced.trim(),
        source: 'manual',
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      if (lyrics.isEmpty) {
        await library.deleteLyrics(lyrics.trackId);
      } else {
        await library.saveLyrics(lyrics);
      }
      if (mounted) setState(() => _setRecord(lyrics.isEmpty ? null : lyrics));
    } on FormatException {
      if (mounted)
        feedback(context, context.t('Choose a UTF-8 LRC file under 512 KB.'));
    } on Exception {
      if (mounted) feedback(context, context.t('Lyrics could not be saved.'));
    } finally {
      if (mounted) setState(() => _editing = false);
    }
  }

  Future<(bool, String, String)> _editLiquidLyrics(
    String plain,
    String synced,
  ) async {
    final plainController = TextEditingController(text: plain);
    final syncedController = TextEditingController(text: synced);
    try {
      final saved = await liquid.GlassDialog.show<bool>(
        context: context,
        title: context.t('Edit lyrics'),
        barrierDismissible: true,
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                liquid.GlassTextField(
                  controller: plainController,
                  placeholder: context.t('Paste or write the lyrics here'),
                  minLines: 3,
                  maxLines: 7,
                  keyboardType: TextInputType.multiline,
                  surfaceStyle: liquid.GlassSurfaceStyle.solid,
                ),
                const SizedBox(height: 12),
                liquid.GlassTextField(
                  controller: syncedController,
                  placeholder: context.t('Synced LRC'),
                  minLines: 3,
                  maxLines: 7,
                  keyboardType: TextInputType.multiline,
                  surfaceStyle: liquid.GlassSurfaceStyle.solid,
                ),
              ],
            ),
          ),
        ),
        actions: [
          liquid.GlassDialogAction(
            label: context.t('Cancel'),
            onPressed: () =>
                Navigator.of(context, rootNavigator: true).pop(false),
          ),
          liquid.GlassDialogAction(
            label: context.t('Save'),
            isPrimary: true,
            onPressed: () {
              final value = syncedController.text.trim();
              if (value.isNotEmpty && parseLrc(value).isEmpty) {
                feedback(
                  context,
                  context.t('Add at least one valid LRC timestamp.'),
                );
                return;
              }
              Navigator.of(context, rootNavigator: true).pop(true);
            },
          ),
        ],
      );
      return (
        saved == true,
        plainController.text,
        syncedController.text,
      );
    } finally {
      plainController.dispose();
      syncedController.dispose();
    }
  }

  void _resumeFollowing() => setState(() {
    _follow = true;
    _lastActive = -2;
  });

  @override
  Widget build(BuildContext context) => StreamBuilder<MediaItem?>(
    stream: widget.app.playback.mediaItem,
    initialData: widget.app.playback.mediaItem.value,
    builder: (context, snapshot) {
      final current = snapshot.data?.id == widget.item.id;
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.t('Lyrics'),
                    style: context.type.titleLarge,
                  ),
                ),
                if (_lines.isNotEmpty && current)
                  LiquidIcon(
                    tooltip: context.t('Follow playback'),
                    isSelected: _follow,
                    selectedIcon: const Icon(Icons.my_location_rounded),
                    color: _follow ? context.colors.primary : null,
                    onPressed: _follow ? null : _resumeFollowing,
                    icon: const Icon(Icons.my_location_rounded),
                  ),
                LiquidIcon(
                  tooltip: context.t('Find lyrics online'),
                  onPressed: _busy ? null : () => _load(),
                  icon: const Icon(Icons.travel_explore_rounded),
                ),
                AuralisGlassAppearance.isLiquid(context)
                    ? LiquidIcon(
                        tooltip: context.t('Edit lyrics'),
                        onPressed: _busy
                            ? null
                            : () async {
                                final importFile = await options<bool>(
                                  context,
                                  context.t('Edit lyrics'),
                                  [
                                    (
                                      value: false,
                                      label: context.t('Edit lyrics'),
                                      icon: Icons.edit_outlined,
                                      selected: false,
                                    ),
                                    (
                                      value: true,
                                      label: context.t('Import LRC file'),
                                      icon: Icons.file_open_outlined,
                                      selected: false,
                                    ),
                                  ],
                                );
                                if (!context.mounted || importFile == null) {
                                  return;
                                }
                                await _edit(importFile: importFile);
                              },
                        icon: const Icon(Icons.more_vert_rounded),
                      )
                    : PopupMenuButton<bool>(
                        tooltip: context.t('Edit lyrics'),
                        enabled: !_busy,
                        onSelected: (importFile) =>
                            _edit(importFile: importFile),
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: false,
                            child: Text(context.t('Edit lyrics')),
                          ),
                          PopupMenuItem(
                            value: true,
                            child: Text(context.t('Import LRC file')),
                          ),
                        ],
                      ),
              ],
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                '${widget.item.title} · ${context.artist(widget.item.artist)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.muted,
              ),
            ),
            const SizedBox(height: 8),
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: _lines.isNotEmpty && current
                  ? StreamBuilder<Duration>(
                      stream: widget.app.playback.player.positionStream,
                      initialData: widget.app.playback.player.position,
                      builder: (context, snapshot) =>
                          _content(context, snapshot.data),
                    )
                  : _content(context, null),
            ),
            if (_record?.isEmpty == false)
              Text(
                context.t(
                  _record?.source == 'LRCLIB'
                      ? 'Lyrics from LRCLIB'
                      : 'Saved on this device',
                ),
                textAlign: TextAlign.center,
                style: context.type.bodySmall,
              ),
          ],
        ),
      );
    },
  );

  Widget _content(BuildContext context, Duration? position) {
    final scroll = widget.scrollController;
    if (_lines.isNotEmpty) {
      var low = 0;
      var high = _lines.length;
      while (position != null && low < high) {
        final middle = (low + high) >> 1;
        if (_lines[middle].at <= position) {
          low = middle + 1;
        } else {
          high = middle;
        }
      }
      final active = low - 1;
      final extent = 24 + MediaQuery.textScalerOf(context).scale(22) * 2;
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      if (_follow && active != _lastActive) {
        _lastActive = active;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              !_follow ||
              !_current ||
              active != _lastActive ||
              !scroll.hasClients)
            return;
          final viewport = scroll.position.viewportDimension;
          final target = (active * extent - (viewport - extent) * .36).clamp(
            0.0,
            scroll.position.maxScrollExtent,
          );
          if ((scroll.offset - target).abs() < 1) return;
          if (reduceMotion) {
            scroll.jumpTo(target);
          } else {
            unawaited(
              scroll.animateTo(
                target,
                duration: gentle,
                curve: Curves.easeOutCubic,
              ),
            );
          }
        });
      }
      return NotificationListener<ScrollStartNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 &&
              notification.dragDetails != null &&
              _follow &&
              _current) {
            setState(() => _follow = false);
          }
          return false;
        },
        child: ListView.builder(
          controller: scroll,
          itemExtent: extent,
          itemCount: _lines.length,
          itemBuilder: (context, index) {
            final line = _lines[index];
            final selected = index == active;
            return Semantics(
              selected: selected,
              child: InkWell(
                onTap: position == null
                    ? null
                    : () => attempt(context, () async {
                        await widget.app.playback.seekForTrack(
                          widget.item.id,
                          line.at,
                        );
                        if (mounted && !_follow) _resumeFollowing();
                      }),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      line.text.isEmpty ? '♪' : line.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: selected ? 22 : 17,
                        height: 1.15,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected
                            ? context.colors.onSurface
                            : context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
    }
    final plain = _record?.plain.trim().isNotEmpty == true
        ? _record!.plain.trim()
        : _record?.synced.trim() ?? '';
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      children: [
        if (plain.isNotEmpty)
          Text(
            plain,
            textAlign: TextAlign.center,
            style: context.type.titleLarge?.copyWith(height: 1.7),
          )
        else if (!_loading)
          BlankState(
            icon: Icons.lyrics_rounded,
            title: context.t(_error ?? 'Lyrics not found'),
            detail: context.t(
              'Add lyrics yourself, or search again when you are online.',
            ),
            action: AuralisGlassAppearance.isLiquid(context)
                ? LiquidAction.icon(
                    onPressed: _busy ? null : () => _edit(),
                    icon: const Icon(Icons.edit_rounded),
                    label: Text(context.t('Add lyrics')),
                  )
                : TextButton.icon(
                    onPressed: _busy ? null : () => _edit(),
                    icon: const Icon(Icons.edit_rounded),
                    label: Text(context.t('Add lyrics')),
                  ),
          ),
      ],
    );
  }
}

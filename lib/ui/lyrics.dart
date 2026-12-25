import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/lyrics.dart';
import '../music/picked_file.dart';
import 'components.dart';

Future<void> openLyrics(
  BuildContext context,
  AppController app,
  MediaItem item,
) {
  if (isLandscapePhoneLayout(context)) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: .46),
      builder: (dialogContext) {
        final size = MediaQuery.sizeOf(dialogContext);
        final viewInsets = MediaQuery.viewInsetsOf(dialogContext);
        final availableHeight = (size.height - viewInsets.vertical - 36)
            .clamp(0.0, size.height)
            .toDouble();
        final availableWidth = (size.width - viewInsets.horizontal - 36)
            .clamp(0.0, size.width)
            .toDouble();
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
          child: SizedBox(
            width: math.min(size.width * .82, availableWidth),
            height: math.min(size.height * .88, availableHeight),
            child: DraggableScrollableSheet(
              expand: true,
              initialChildSize: 1,
              minChildSize: 1,
              maxChildSize: 1,
              builder: (context, controller) => SafeArea(
                top: false,
                minimum: const EdgeInsets.all(10),
                child: Glass(
                  radius: 30,
                  role: GlassRole.floating,
                  elevation: true,
                  child: RepaintBoundary(
                    child: _LyricsPanel(
                      app: app,
                      item: item,
                      scrollController: controller,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  return showModalBottomSheet<void>(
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
            minChildSize: .10,
            maxChildSize: .96,
            shouldCloseOnMinExtent: true,
            snap: true,
            snapSizes: const [.62, .90],
            builder: (context, controller) => SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Glass(
                radius: 34,
                role: GlassRole.floating,
                elevation: false,
                child: RepaintBoundary(
                  child: _LyricsPanel(
                    app: app,
                    item: item,
                    scrollController: controller,
                  ),
                ),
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
  late Stream<int> _activeLines;
  double _lyricsMetricsWidth = -1;
  String _lyricsMetricsKey = '';
  List<double> _lyricsItemExtents = const [];
  List<double> _lyricsLineOffsets = const [];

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
    _activeLines = widget.app.playback.player.positionStream
        .map(_lineAt)
        .distinct();
    _lastActive = -2;
    _lyricsMetricsWidth = -1;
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
        final file = await FilePicker.pickFile(
          dialogTitle: context.t('Import LRC file'),
          type: FileType.any,
        );
        if (!mounted || file == null) return;
        if (!file.name.toLowerCase().endsWith('.lrc'))
          throw const FormatException();
        synced = utf8.decode(await readPickedFile(file, maxBytes: 512 * 1024));
        if (!mounted) return;
      }
      final form = GlobalKey<FormState>();
      final save = await showDialog<bool>(
        context: context,
        useSafeArea: true,
        builder: (context) {
          final landscape = isLandscapePhoneLayout(context);
          final size = MediaQuery.sizeOf(context);
          final viewInsets = MediaQuery.viewInsetsOf(context);
          final availableHeight = (size.height - viewInsets.vertical - 48)
              .clamp(0.0, size.height)
              .toDouble();
          return AlertDialog(
            scrollable: landscape,
            insetPadding: EdgeInsets.symmetric(
              horizontal: landscape
                  ? (size.width * .12).clamp(24.0, 96.0).toDouble()
                  : 40,
              vertical: landscape ? 12 : 24,
            ),
            title: Text(context.t('Edit lyrics')),
            content: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: landscape
                    ? math.min(size.height * .55, availableHeight)
                    : double.infinity,
              ),
              child: SizedBox(
                width: landscape ? size.width * .68 : 480,
                child: SingleChildScrollView(
                  child: Form(
                    key: form,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextFormField(
                          initialValue: plain,
                          onChanged: (value) => plain = value,
                          minLines: landscape ? 2 : 3,
                          maxLines: landscape ? 4 : 7,
                          keyboardType: TextInputType.multiline,
                          decoration: InputDecoration(
                            labelText: context.t('Plain lyrics'),
                            hintText: context.t(
                              'Paste or write the lyrics here',
                            ),
                            alignLabelWithHint: true,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          initialValue: synced,
                          onChanged: (value) => synced = value,
                          minLines: landscape ? 2 : 3,
                          maxLines: landscape ? 4 : 7,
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
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.t('Cancel')),
              ),
              FilledButton(
                onPressed: () {
                  if (form.currentState?.validate() == true) {
                    Navigator.pop(context, true);
                  }
                },
                child: Text(context.t('Save')),
              ),
            ],
          );
        },
      );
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
                  IconButton(
                    tooltip: context.t('Follow playback'),
                    isSelected: _follow,
                    onPressed: _follow ? null : _resumeFollowing,
                    icon: const Icon(Icons.my_location_rounded),
                  ),
                IconButton(
                  tooltip: context.t('Find lyrics online'),
                  onPressed: _busy ? null : () => _load(),
                  icon: const Icon(Icons.travel_explore_rounded),
                ),
                PopupMenuButton<bool>(
                  tooltip: context.t('Edit lyrics'),
                  enabled: !_busy,
                  onSelected: (importFile) => _edit(importFile: importFile),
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
              child: RepaintBoundary(
                child: _lines.isNotEmpty && current
                    ? StreamBuilder<int>(
                        key: ObjectKey(_lines),
                        stream: _activeLines,
                        initialData: _lineAt(
                          widget.app.playback.player.position,
                        ),
                        builder: (context, snapshot) =>
                            _content(context, snapshot.data),
                      )
                    : _content(context, null),
              ),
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

  int _lineAt(Duration position) {
    var low = 0;
    var high = _lines.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (_lines[middle].at <= position) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low - 1;
  }

  Widget _content(BuildContext context, int? currentLine) {
    final scroll = widget.scrollController;
    if (_lines.isNotEmpty) {
      final active = currentLine ?? -1;
      final reduceMotion = MediaQuery.disableAnimationsOf(context);

      return LayoutBuilder(
        builder: (context, constraints) {
          const activeFontSize = 18.0;
          const inactiveFontSize = 15.5;
          const lineHeight = 1.3;
          const horizontalPadding = 10.0;
          const verticalPadding = 12.0;
          const minimumItemHeight = 64.0;

          final textScaler = MediaQuery.textScalerOf(context);
          final baseStyle = DefaultTextStyle.of(context).style;
          final activeStyle = baseStyle.copyWith(
            fontSize: activeFontSize,
            height: lineHeight,
            fontWeight: FontWeight.w700,
            color: context.colors.onSurface,
          );
          final inactiveStyle = baseStyle.copyWith(
            fontSize: inactiveFontSize,
            height: lineHeight,
            fontWeight: FontWeight.w500,
            color: context.colors.onSurfaceVariant,
          );

          final availableTextWidth =
              (constraints.maxWidth - horizontalPadding * 2)
                  .clamp(1.0, double.infinity)
                  .toDouble();
          final metricsKey = [
            textScaler.scale(activeFontSize).toStringAsFixed(3),
            textScaler.scale(inactiveFontSize).toStringAsFixed(3),
            baseStyle.fontFamily ?? '',
            baseStyle.letterSpacing?.toString() ?? '',
            baseStyle.wordSpacing?.toString() ?? '',
          ].join('|');

          if ((_lyricsMetricsWidth - availableTextWidth).abs() > 0.5 ||
              _lyricsMetricsKey != metricsKey ||
              _lyricsItemExtents.length != _lines.length) {
            final extents = List<double>.filled(
              _lines.length,
              minimumItemHeight,
            );
            final offsets = List<double>.filled(_lines.length + 1, 0);

            for (var index = 0; index < _lines.length; index++) {
              final text = _lines[index].text.isEmpty
                  ? '♪'
                  : _lines[index].text;
              final painter = TextPainter(
                text: TextSpan(text: text, style: activeStyle),
                textDirection: Directionality.of(context),
                textScaler: textScaler,
              )..layout(maxWidth: availableTextWidth);

              final measuredHeight = painter.height + verticalPadding * 2;
              extents[index] = measuredHeight < minimumItemHeight
                  ? minimumItemHeight
                  : measuredHeight;
              offsets[index + 1] = offsets[index] + extents[index];
            }

            _lyricsMetricsWidth = availableTextWidth;
            _lyricsMetricsKey = metricsKey;
            _lyricsItemExtents = extents;
            _lyricsLineOffsets = offsets;
          }

          final itemExtents = _lyricsItemExtents;
          final lineOffsets = _lyricsLineOffsets;

          if (_follow &&
              active >= 0 &&
              active < _lines.length &&
              active != _lastActive) {
            _lastActive = active;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted ||
                  !_follow ||
                  !_current ||
                  active != _lastActive ||
                  !scroll.hasClients) {
                return;
              }

              final viewport = scroll.position.viewportDimension;
              final itemHeight = itemExtents[active];
              final freeSpace = viewport > itemHeight
                  ? viewport - itemHeight
                  : 0.0;
              final target =
                  (lineOffsets[active] - freeSpace * .36)
                      .clamp(0.0, scroll.position.maxScrollExtent)
                      .toDouble();

              if ((scroll.offset - target).abs() < 1) return;
              if (reduceMotion) {
                scroll.jumpTo(target);
              } else {
                unawaited(
                  scroll.animateTo(
                    target,
                    duration: const Duration(milliseconds: 360),
                    curve: Curves.easeInOutCubic,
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
              itemCount: _lines.length,
              itemExtentBuilder: (index, _) =>
                  index < itemExtents.length ? itemExtents[index] : null,
              itemBuilder: (context, index) {
                final line = _lines[index];
                final selected = index == active;
                return Semantics(
                  selected: selected,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: currentLine == null
                        ? null
                        : () => attempt(context, () async {
                            await widget.app.playback.seekForTrack(
                              widget.item.id,
                              line.at,
                            );
                            if (mounted && !_follow) _resumeFollowing();
                          }),
                    child: AnimatedContainer(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                        vertical: verticalPadding,
                      ),
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 230),
                      curve: Curves.easeInOutCubic,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        color: context.colors.primary.withValues(
                          alpha: selected ? .09 : 0,
                        ),
                      ),
                      child: AnimatedDefaultTextStyle(
                        duration: reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 260),
                        curve: Curves.easeInOutCubic,
                        style: selected ? activeStyle : inactiveStyle,
                        child: Text(
                          line.text.isEmpty ? '♪' : line.text,
                          textAlign: TextAlign.center,
                          softWrap: true,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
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
            action: TextButton.icon(
              onPressed: _busy ? null : () => _edit(),
              icon: const Icon(Icons.edit_rounded),
              label: Text(context.t('Add lyrics')),
            ),
          ),
      ],
    );
  }
}

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/track.dart';
import 'components.dart';

Future<void> editTrackMetadata(
  BuildContext context,
  AppController app,
  Track track,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: Glass(
        radius: 28,
        child: _EditMetadataPanel(app: app, track: track),
      ),
    ),
  ),
);

class _EditMetadataPanel extends StatefulWidget {
  const _EditMetadataPanel({required this.app, required this.track});

  final AppController app;
  final Track track;

  @override
  State<_EditMetadataPanel> createState() => _EditMetadataPanelState();
}

class _EditMetadataPanelState extends State<_EditMetadataPanel> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.track.title);
  late final _artist = TextEditingController(text: widget.track.artist);
  late final _album = TextEditingController(text: widget.track.album);
  late final _albumArtist = TextEditingController(
    text: widget.track.albumArtist ?? '',
  );
  late final _genre = TextEditingController(text: widget.track.genre ?? '');
  late final _trackNumber = TextEditingController(
    text: widget.track.trackNumber?.toString() ?? '',
  );

  String? _artworkPath;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    _album.dispose();
    _albumArtist.dispose();
    _genre.dispose();
    _trackNumber.dispose();
    super.dispose();
  }

  Future<void> _chooseArtwork() async {
    try {
      final selection = await FilePicker.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );
      if (!mounted || selection == null || selection.files.isEmpty) return;
      final path = selection.files.single.path;
      if (path == null || path.isEmpty) {
        feedback(context, context.t('The selected image could not be read.'));
        return;
      }

      final extension = path.split('.').last.toLowerCase();
      if (!const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension)) {
        feedback(context, context.t('Choose a JPG, PNG, or WebP image.'));
        return;
      }
      final size = await File(path).length();
      if (size == 0 || size > 12 * 1024 * 1024) {
        feedback(context, context.t('Artwork must be smaller than 12 MB.'));
        return;
      }
      setState(() => _artworkPath = path);
    } on Exception {
      if (mounted) {
        feedback(context, context.t('The selected image could not be read.'));
      }
    }
  }

  Future<void> _save() async {
    if (_saving || _formKey.currentState?.validate() != true) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await widget.app.updateTrackMetadata(
        widget.track,
        title: _title.text,
        artist: _artist.text,
        album: _album.text,
        albumArtist: _albumArtist.text,
        genre: _genre.text,
        trackNumber: int.tryParse(latinDigits(_trackNumber.text.trim())),
        artworkSourcePath: _artworkPath,
      );
      if (mounted) {
        feedback(context, context.t('Track metadata updated.'));
        Navigator.pop(context);
      }
    } on Object {
      if (mounted) {
        feedback(context, context.t('Track metadata could not be saved.'));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
    child: Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.t('Edit metadata'),
                  style: context.type.titleLarge,
                ),
              ),
              IconButton(
                tooltip: context.t('Close'),
                onPressed: _saving ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox.square(
                dimension: 76,
                child: Artwork(
                  path: _artworkPath ?? widget.track.artworkPath,
                  radius: 14,
                  decodeSize: 228,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.t('Album artwork'),
                      style: context.type.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      context.t('Choose a new cover image for this track.'),
                      style: context.muted,
                    ),
                    const SizedBox(height: 7),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _chooseArtwork,
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: Text(context.t('Change artwork')),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _title,
            textInputAction: TextInputAction.next,
            enabled: !_saving,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: context.t('Track title'),
              prefixIcon: const Icon(Icons.music_note_rounded),
            ),
            validator: (value) => value?.trim().isNotEmpty == true
                ? null
                : context.t('A title is required.'),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _artist,
            textInputAction: TextInputAction.next,
            enabled: !_saving,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: context.t('Artist'),
              prefixIcon: const Icon(Icons.person_outline_rounded),
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _album,
            textInputAction: TextInputAction.next,
            enabled: !_saving,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: context.t('Album'),
              prefixIcon: const Icon(Icons.album_outlined),
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _albumArtist,
            textInputAction: TextInputAction.next,
            enabled: !_saving,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: context.t('Album artist'),
              prefixIcon: const Icon(Icons.groups_outlined),
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _genre,
            textInputAction: TextInputAction.next,
            enabled: !_saving,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: context.t('Genre'),
              prefixIcon: const Icon(Icons.category_outlined),
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _trackNumber,
            enabled: !_saving,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _save(),
            decoration: InputDecoration(
              labelText: context.t('Track number'),
              prefixIcon: const Icon(Icons.numbers_rounded),
            ),
            validator: (value) {
              final text = value?.trim() ?? '';
              final number = int.tryParse(latinDigits(text));
              if (text.isEmpty || (number != null && number > 0)) return null;
              return context.t('Enter a valid track number.');
            },
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(context.t('Save changes')),
          ),
        ],
      ),
    ),
  );
}
